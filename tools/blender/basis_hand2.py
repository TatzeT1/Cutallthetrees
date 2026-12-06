"""CUT ALL THE TREES – Hand-Stationen Teil 2: Verkaufsklappe, Entrindebank, Leimtopf, Lackierstand, Handpresse, Schoepfsieb.
Fortsetzung von basis_a2.py (gleiche Konventionen, gleiche Palette, eigene Arbeit, CC0, prozedural).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_hand2.py -- [noexport] [only=hand_press,...]
Erzeugt assets/models/base/hand/<name>.glb, haengt die Eintraege an manifest.json an und schreibt je Modell ein
Vorschaubild nach docs/art/werk/base_hand/. Den Vorschaubogen docs/art/preview_hand_stationen.png erzeugt
    blender -b --factory-startup --python tools/blender/basis_hand2.py -- sheet

Konventionen: Meter, Blender Z-up (glTF Y-up), Front = +Y (Godot -Z), Ursprung am Boden-Mittelpunkt. Bewegliche Teile
sind eigene Objekte mit Ursprung an der Drehachse. Marker `input_point` / `output_point` sind Empties.
Keine Animationen (wie die uebrigen Hand-Stationen): Godot ruckelt den ersten vorhandenen Pivot im Minigame.

  hand_sell_hatch   Verkaufsklappe.  Nodes: body, flap (Pivot am Scharnier, Drehachse X), goods
  hand_debark_bench Entrindebank.    Nodes: body, log, knife (Pivot am Messergriff), bark
  hand_glue_pot     Leimtopf.        Nodes: body, stirrer (Pivot am Topfrand), steam
  hand_spray_booth  Lackierstand.    Nodes: body, spray (Pivot am Pumpenschlauch), chair
  hand_press        Handpresse.      Nodes: body, press (Pivot Mitte Spindelkopf, Hub = Z), boards
  hand_paper_sieve  Schoepfsieb.     Nodes: body, sieve (Pivot am Rahmengriff), sheets
"""

import math
import os
import random
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
K, KK, C, box = W.K, W.KK, W.C, W.box
DIR = 'base/hand'
TAU = 2 * math.pi
BUDGET = (200, 1500)
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
VIEW = {'yaw': 145, 'width': 3.2}


def bx(mb, c, s, name, base=3, rot=0.0):
    KK.box_m(mb, Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot, 4, 'Z'), s, name, base, bevel=0)


def bm(mb, M, s, name, base=3, off=(0, 0, 0)):
    KK.box_m(mb, M, s, name, base, bevel=0, offset=off)


def shift(mb, v):
    v = Vector(v)
    mb.v = [Vector(p) + v for p in mb.v]
    return mb


def cyl(mb, a, b, r, name, base=3, sides=6, **kw):
    W.cylinder(mb, a, b, r, sides, name, base, **kw)


def folder(mb, x, y, z, name, rot=0.0):
    """Aktenordner (liegend, Ruecken zeigt nach +Y): Pappkoerper, helle Rueckenleiste. Hoehe 0,07."""
    M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rot, 4, 'Z')
    bm(mb, M, (0.26, 0.32, 0.07), name, 3, off=(0, 0, 0.035))
    bm(mb, M, (0.26, 0.04, 0.072), 'cream', 3, off=(0, 0.14, 0.035))


def tape(mb, c, s, rot=0.0):
    """Streifen Klebeband (gelb), liegt knapp ueber der Flaeche."""
    bx(mb, c, s, 'signal', 3, rot)


def pail(mb, cx, cy, z0=0.0, r0=0.13, r1=0.18, h=0.28, name='blech', fill=None):
    M = Matrix.Translation((cx, cy, z0))
    W.lathe(mb, M, [(0, 0), (r0, 0), (r1, h), (r1 - 0.02, h), (r0 - 0.02, 0.03), (0, 0.03)], 8,
            [C('blech_dark'), C(name, 3), C(name, 5), C('blech_dark'), C('blech_dark', 2)], phase=0.0)
    pts = [(cx + r1 * math.cos(a), cy, z0 + h + 0.02 + r1 * math.sin(a) * 0.8) for a in (0, 0.8, 1.57, 2.34, 3.14)]
    W.pipe(mb, pts, 0.01, 'wood', 3, sides=4, cap=True)
    if fill:
        cyl(mb, (cx, cy, z0 + h - 0.05), (cx, cy, z0 + h - 0.03), r1 - 0.03, fill, 3, sides=8)


def clamp(mb, c, opening, name='werk_green', axis='x'):
    """Schraubzwinge als Dreiergruppe (Backe, Spindel, Griff); opening = lichte Weite entlang axis."""
    cx, cy, cz = c
    if axis == 'x':
        bx(mb, (cx - opening / 2 - 0.02, cy, cz), (0.04, 0.05, 0.16), name, 3)
        bx(mb, (cx + opening / 2 + 0.02, cy, cz), (0.04, 0.05, 0.16), name, 3)
        bx(mb, (cx, cy, cz + 0.07), (opening + 0.08, 0.04, 0.03), name, 3)
        cyl(mb, (cx + opening / 2 + 0.02, cy, cz - 0.05), (cx + opening / 2 - 0.1, cy, cz - 0.05), 0.014, 'steel', 4, sides=4)
        bx(mb, (cx + opening / 2 + 0.04, cy, cz - 0.05), (0.02, 0.1, 0.02), 'werk_navy', 3)
    else:
        bx(mb, (cx, cy - opening / 2 - 0.02, cz), (0.05, 0.04, 0.16), name, 3)
        bx(mb, (cx, cy + opening / 2 + 0.02, cz), (0.05, 0.04, 0.16), name, 3)
        bx(mb, (cx, cy, cz + 0.07), (0.04, opening + 0.08, 0.03), name, 3)
        cyl(mb, (cx, cy + opening / 2 + 0.02, cz - 0.05), (cx, cy + opening / 2 - 0.1, cz - 0.05), 0.014, 'steel', 4, sides=4)
        bx(mb, (cx, cy + opening / 2 + 0.04, cz - 0.05), (0.1, 0.02, 0.02), 'werk_navy', 3)


def trestle(mb, x, y, w, h, d, name='wood'):
    """Bockgestell (A-Form in YZ), Breite w entlang X."""
    for s in (-1, 1):
        W.beam(mb, (x, y + s * d / 2, 0.04), (x, y + s * 0.04, h - 0.04), w, 0.07, name, 3)
    bx(mb, (x, y, h - 0.04), (w, 0.16, 0.08), 'wood_light', 3)


def ringlog(mb, a, b, r, sides=8, bark='bark'):
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    M = W.axis_M(a, b - a)
    e1, e2 = C('debarked_end'), C('wood_light', 3)
    prof = [(0, 0), (0.3 * r, 0), (0.55 * r, 0), (0.8 * r, 0), (0.93 * r, 0), (r, 0.03), (r, L - 0.03),
            (0.93 * r, L), (0.8 * r, L), (0.55 * r, L), (0.3 * r, L), (0, L)]
    cells = [e1, e2, e1, e2, C('bark_light'), C(bark), C('bark_light'), e2, e1, e2, e1]
    W.lathe(mb, M, prof, sides, cells, phase=math.pi / sides)


def tube(mb, a, b, r, name, base=3, sides=8):
    """Offener Zylinder-Mantel (nur Seitenflaechen, z. B. Stammstueck ohne Stirn)."""
    cyl(mb, a, b, r, name, base, sides=sides, cap=False)


# ================================================================== Verkaufsklappe

def hand_sell_hatch():
    rng = random.Random(3)
    body = K.MB()
    HX, HY = 0.75, 0.42                      # halbe Breite / Tiefe
    CZ = 0.98                                # Thekenhoehe
    # Palettenthek-Unterbau: Latten vorn, Pfosten
    for sx in (-1, 1):
        bx(body, (sx * (HX - 0.05), 0, 0.5), (0.10, 0.84, 1.0), 'wood', 3)
    bx(body, (0, -HY + 0.04, 0.55), (1.5, 0.06, 1.1), 'wood_dark', 3)                # Rueckwand unten
    for i in range(5):                                                                 # Frontlatten
        bx(body, (0, HY - 0.03, 0.14 + i * 0.17), (1.4, 0.05, 0.13), 'wood_light', 2 + i % 3)
    bx(body, (0, 0.0, CZ - 0.03), (1.62, 0.9, 0.06), 'wood', 4)                       # Thekenplatte
    bx(body, (0, HY + 0.02, CZ - 0.07), (1.62, 0.04, 0.03), 'wood_dark', 3)
    # Rueckaufbau mit Fensteroeffnung: zwei Pfosten, Sturz, Dach
    for sx in (-1, 1):
        bx(body, (sx * (HX - 0.05), -HY + 0.06, 1.38), (0.09, 0.09, 0.8), 'wood_dark', 3)
    bx(body, (0, -HY + 0.06, 1.8), (1.6, 0.1, 0.1), 'wood_dark', 3)
    bx(body, (0, -HY + 0.06, 1.2), (1.4, 0.05, 0.12), 'wood', 3)                       # Fensterbank hinten
    bx(body, (0, -HY + 0.04, 1.5), (0.9, 0.04, 0.5), 'blech_dark', 3)                  # Blech als Rueckwand im Fenster
    bx(body, (0, -0.03, 1.88), (1.7, 1.0, 0.04), 'blech', 3, rot=0.0)                  # Wellblechdach
    for i in range(7):
        bx(body, (-0.72 + i * 0.24, -0.03, 1.915), (0.07, 1.0, 0.025), 'blech_light', 3)
    # Klebeband als Reparatur am Dach und am Pfosten
    tape(body, (0.4, 0.2, 1.906), (0.18, 0.5, 0.004), 0.0)
    tape(body, (-0.7, -HY + 0.06, 1.6), (0.10, 0.10, 0.2), 0.0)
    # Schild: leere Tafel an zwei Ketten (ohne Schrift), Preisschild
    bx(body, (0.0, HY + 0.07, 1.62), (0.8, 0.04, 0.30), 'werk_green', 3)
    bx(body, (0.0, HY + 0.095, 1.62), (0.7, 0.012, 0.2), 'werk_green_light', 3)
    for sx in (-1, 1):
        cyl(body, (sx * 0.34, HY + 0.07, 1.77), (sx * 0.34, HY + 0.07, 1.84), 0.01, 'chain', 3, sides=4)
    # Aktenordner als Unterlage unter der Kasse, Kassenbox (Blechkasse mit Klebeband)
    for i, nm in enumerate(('werk_navy', 'container_red', 'werk_green')):
        folder(body, -0.45, 0.02, CZ + i * 0.07, nm, rot=0.15 * (i - 1))
    bx(body, (-0.45, 0.0, CZ + 0.245), (0.30, 0.22, 0.14), 'blech', 3)
    bx(body, (-0.45, 0.0, CZ + 0.32), (0.32, 0.24, 0.02), 'blech_dark', 3)
    tape(body, (-0.45, 0.0, CZ + 0.332), (0.04, 0.24, 0.004), 0.0)
    bx(body, (-0.45, 0.115, CZ + 0.25), (0.06, 0.02, 0.05), 'light', 3)
    # Glocke
    cyl(body, (0.6, 0.18, CZ), (0.6, 0.18, CZ + 0.03), 0.07, 'gold', 3, sides=8)
    W.lathe(body, Matrix.Translation((0.6, 0.18, CZ + 0.03)), [(0.06, 0), (0.05, 0.04), (0.02, 0.07), (0, 0.075)], 8,
            [C('gold', 3), C('gold_light', 3), C('gold', 5)])
    # Kisten und Sack neben der Theke (Warenlager)
    bx(body, (HX + 0.22, 0.05, 0.14), (0.34, 0.5, 0.28), 'cardboard', 3)
    bx(body, (HX + 0.22, 0.05, 0.285), (0.36, 0.52, 0.03), 'cardboard_dark', 3)
    tape(body, (HX + 0.22, 0.05, 0.303), (0.06, 0.52, 0.004), 0.0)
    # Waage vorn (Fussplatte, Saeule, Schale)
    cyl(body, (-1.0, 0.1, 0.0), (-1.0, 0.1, 0.05), 0.15, 'werk_navy', 3, sides=8)
    cyl(body, (-1.0, 0.1, 0.05), (-1.0, 0.1, 0.62), 0.03, 'steel', 4, sides=6)
    bx(body, (-1.0, 0.1, 0.66), (0.34, 0.04, 0.02), 'steel', 3)
    cyl(body, (-1.16, 0.1, 0.5), (-1.16, 0.1, 0.56), 0.1, 'werk_orange', 3, sides=8)
    cyl(body, (-0.84, 0.1, 0.5), (-0.84, 0.1, 0.56), 0.1, 'werk_orange', 3, sides=8)
    # Klappe: Holzbrett am Scharnier oben, mit Stuetzstab, Pivot = Scharnierkante
    HP = Vector((0.0, HY + 0.02, 1.52))
    flap = K.MB()
    bm(flap, Matrix.Translation(HP) @ Matrix.Rotation(-0.5, 4, 'X'), (1.2, 0.04, 0.5), 'wood_light', 3, off=(0, 0, -0.25))
    bm(flap, Matrix.Translation(HP) @ Matrix.Rotation(-0.5, 4, 'X'), (1.2, 0.05, 0.05), 'wood_dark', 3, off=(0, 0.005, -0.5))
    tape(flap, (0.3, HP.y + 0.0, HP.z - 0.2), (0.12, 0.02, 0.3), 0.0)
    for sx in (-1, 1):
        cyl(flap, (sx * 0.55, HP.y + 0.04, HP.z - 0.4), (sx * 0.55, HP.y + 0.4, HP.z - 0.52), 0.015, 'wood_dark', 3, sides=4)
    # Ware auf der Theke (eigener Node: Bretterstapel, Saecke)
    goods = K.MB()
    for i in range(4):
        bx(goods, (0.2, 0.08, CZ + 0.03 + i * 0.05), (0.40, 0.26, 0.045), 'wood_light', 3 + i % 2)
    bx(goods, (0.55, -0.08, CZ + 0.09), (0.2, 0.14, 0.18), 'sack', 3, rot=0.3)
    # Aufgeklebter Zettel am Fenster (leer)
    bx(body, (0.3, -HY + 0.075, 1.5), (0.14, 0.01, 0.18), 'doc', 3)
    return {'name': 'hand_sell_hatch', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('goods', goods, None), ('flap', flap, tuple(HP))],
        'empties': [('input_point', (0.2, 0.08, CZ + 0.3)), ('output_point', (0.0, HY + 0.2, CZ + 0.05))],
        'view': dict(VIEW)}


# ================================================================== Entrindebank

def hand_debark_bench():
    rng = random.Random(5)
    body = K.MB()
    LZ, LR, LL = 0.62, 0.20, 1.5            # Stammachse (Z), Radius, Laenge (Achse X)
    for x in (-0.6, 0.6):                   # zwei Boecke mit V-Auflage
        for s in (-1, 1):
            W.beam(body, (x, s * 0.36, 0.04), (x, s * 0.12, 0.5), 0.12, 0.10, 'wood', 3)
        bx(body, (x, 0, 0.30), (0.12, 0.7, 0.06), 'wood_dark', 3)
        for s in (-1, 1):
            bx(body, (x, s * 0.2, 0.47), (0.14, 0.12, 0.08), 'wood_light', 3, rot=s * 0.5)
            bx(body, (x, s * 0.38, 0.03), (0.16, 0.16, 0.06), 'werk_navy', 3)
    bx(body, (0, 0, 0.30), (1.2, 0.06, 0.05), 'wood_dark', 3)
    # Holzanschlag (Daubel) hinten und Schraubzwingen am Stamm
    for x in (-0.28, 0.28):
        clamp(body, (x, 0.0, LZ + LR - 0.05), 0.46, 'werk_green', axis='y')
    # Klebeband um das Stammende (Reparatur)
    tape(body, (0.62, 0.0, LZ + LR + 0.005), (0.06, 0.34, 0.01), 0.0)
    # Eimer fuer Rinde und Aktenordner als Standflaeche daneben
    pail(body, -1.05, 0.3, r0=0.14, r1=0.2, h=0.32, fill='bark')
    for i, nm in enumerate(('werk_orange', 'werk_navy', 'container_red')):
        folder(body, 1.05, 0.2, i * 0.07, nm, rot=0.4 * i)
    bx(body, (1.05, 0.2, 0.225), (0.3, 0.3, 0.02), 'wood', 3)                      # Brett obendrauf
    cyl(body, (1.05, 0.2, 0.235), (1.05, 0.2, 0.33), 0.045, 'werk_green', 3, sides=6)   # Flasche
    # Spaene und Rindenstreifen am Boden
    for _ in range(26):
        a, d = rng.uniform(0, TAU), 0.75 * math.sqrt(rng.uniform(0, 1))
        s = rng.uniform(0.04, 0.12)
        bx(body, (math.cos(a) * d * 1.3, 0.35 + math.sin(a) * d * 0.5, 0.006), (s, s * 0.5, 0.012), 'bark',
           3 + rng.randrange(3), rot=rng.uniform(0, 3))
    # Stamm: halb geschaelt (links Rinde, rechts hell)
    log = K.MB()
    ringlog(log, (-LL / 2, 0, LZ), (0.05, 0, LZ), LR, sides=9)
    tube(log, (0.05, 0, LZ), (LL / 2, 0, LZ), LR - 0.015, 'debarked', 3, sides=9)
    cyl(log, (LL / 2, 0, LZ), (LL / 2 + 0.001, 0, LZ), LR - 0.015, 'debarked_end', 3, sides=9)
    # Rindenstuecke am Stamm (haengen am Uebergang)
    bark = K.MB()
    for i in range(4):
        bx(bark, (0.18 + i * 0.1, -0.12 + 0.07 * (i % 2), 0.12 + 0.2 * i % 0.3), (0.07, 0.04, 0.08), 'bark_light', 3, rot=0.5 * i)
    # Zugmesser: Klinge + zwei Griffe, Pivot am Messer (Hub zieht nach unten)
    KP = Vector((0.1, 0.17, LZ + LR - 0.01))
    knife = K.MB()
    KM = Matrix.Translation(KP)
    bm(knife, KM, (0.42, 0.02, 0.05), 'steel', 4, off=(0, 0, 0.015))
    for s in (-1, 1):
        cyl(knife, KP + Vector((s * 0.21, 0, 0.015)), KP + Vector((s * 0.21, 0.0, 0.17)), 0.026, 'werk_orange', 3, sides=6)
        cyl(knife, KP + Vector((s * 0.21, 0, 0.17)), KP + Vector((s * 0.21, 0.0, 0.2)), 0.032, 'wood_dark', 3, sides=6)
    # Schlegel (Holzhammer) liegt auf dem Boden
    bm(body, Matrix.Translation((0.7, 0.62, 0.05)) @ Matrix.Rotation(0.6, 4, 'Z'), (0.20, 0.09, 0.09), 'wood_dark', 3)
    bm(body, Matrix.Translation((0.7, 0.62, 0.05)) @ Matrix.Rotation(0.6, 4, 'Z'), (0.04, 0.36, 0.035), 'wood', 3, off=(0, -0.2, 0))
    return {'name': 'hand_debark_bench', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('log', log, None), ('bark', bark, None), ('knife', knife, tuple(KP))],
        'empties': [('input_point', (-0.6, 0.0, LZ + LR)), ('output_point', (0.9, 0.0, LZ + LR))],
        'view': dict(VIEW)}


# ================================================================== Leimtopf

def hand_glue_pot():
    rng = random.Random(9)
    body = K.MB()
    PX, PY = 0.0, 0.0
    # Feuerstelle: Ziegelkranz, Glut, Aschebett
    for i in range(6):
        a = i * TAU / 6 + 0.3
        bx(body, (PX + math.cos(a) * 0.42, PY + math.sin(a) * 0.42, 0.11), (0.22, 0.12, 0.22), 'brick', 3 + i % 2, rot=a + 1.57)
    cyl(body, (PX, PY, 0.0), (PX, PY, 0.05), 0.5, 'ash', 3, sides=10)
    cyl(body, (PX, PY, 0.05), (PX, PY, 0.12), 0.3, 'ember', 3, sides=8)
    for i in range(4):
        W.beam(body, (PX + math.cos(i * 1.6) * 0.3, PY + math.sin(i * 1.6) * 0.3, 0.14),
               (PX + math.cos(i * 1.6 + 2.2) * 0.2, PY + math.sin(i * 1.6 + 2.2) * 0.2, 0.2), 0.05, 0.05, 'char', 3)
    # Kupfer-/Eisentopf mit Henkeln, offen, Leim darin
    PZ0, PH = 0.26, 0.52
    W.lathe(body, Matrix.Translation((PX, PY, PZ0)),
            [(0, 0), (0.22, 0), (0.34, 0.2), (0.38, PH), (0.35, PH), (0.31, 0.2), (0.2, 0.05), (0, 0.05)], 10,
            [C('pot_black', 3), C('pot_black', 3), C('pot_black', 4), C('pot_black', 2), C('pot_black', 3),
             C('pot_black', 3), C('pot_black', 3)], phase=0.0)
    W.lathe(body, Matrix.Translation((PX, PY, PZ0 + PH - 0.07)), [(0, 0), (0.33, 0), (0.33, 0.02), (0, 0.02)], 10,
            [C('cake_choc', 3), C('cake_choc', 3), C('cake_choc', 4)], phase=0.0)
    for s in (-1, 1):
        bx(body, (PX + s * 0.4, PY, PZ0 + 0.42), (0.08, 0.05, 0.05), 'steel', 3)
    # Stangengestell ueber dem Feuer fuer das Ruehrwerk
    for s in (-1, 1):
        W.beam(body, (PX + s * 0.62, PY - 0.2, 0.0), (PX + s * 0.62, PY - 0.2, 1.0), 0.07, 0.07, 'wood', 3)
        bx(body, (PX + s * 0.62, PY - 0.2, 0.03), (0.16, 0.2, 0.06), 'werk_navy', 3)
    bx(body, (PX, PY - 0.2, 1.0), (1.4, 0.07, 0.07), 'wood_dark', 3)
    cyl(body, (PX, PY - 0.2, 1.0), (PX, PY - 0.03, 0.78), 0.012, 'chain', 3, sides=4)   # Haken
    # Arbeitstisch rechts: Zwingen halten verleimte Bretter, Pinsel, Leimglas mit Klebeband
    TX = 1.15
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(body, (TX + sx * 0.4, sy * 0.28, 0.35), (0.06, 0.06, 0.7), 'wood', 3)
    bx(body, (TX, 0, 0.72), (1.0, 0.7, 0.05), 'wood_light', 3)
    bx(body, (TX, 0, 0.3), (0.9, 0.6, 0.04), 'wood_dark', 3)
    for i in range(3):
        bx(body, (TX - 0.1, 0.0, 0.775 + i * 0.045), (0.55, 0.3, 0.04), 'wood_light', 2 + i)
    for x in (TX - 0.3, TX + 0.1):
        clamp(body, (x, 0.0, 0.84), 0.3, 'werk_green', axis='y')
    cyl(body, (TX + 0.3, 0.2, 0.745), (TX + 0.3, 0.2, 0.9), 0.06, 'glass', 3, sides=8)
    cyl(body, (TX + 0.3, 0.2, 0.9), (TX + 0.3, 0.2, 0.93), 0.065, 'werk_orange', 3, sides=8)
    tape(body, (TX + 0.3, 0.2, 0.84), (0.13, 0.13, 0.05), 0.0)
    bx(body, (TX + 0.05, -0.2, 0.755), (0.12, 0.04, 0.04), 'wood_dark', 3, rot=0.4)    # Pinsel
    # Eimer Wasser + Saecke Hautleim
    pail(body, -0.95, 0.35, r0=0.13, r1=0.19, h=0.3, fill='water')
    bx(body, (-0.85, -0.5, 0.17), (0.34, 0.24, 0.34), 'sack', 3, rot=0.3)
    bx(body, (-0.85, -0.5, 0.35), (0.22, 0.14, 0.04), 'sack', 4, rot=0.3)
    # Ruehrstab: Pivot = Aufhaengung am Querbalken (wirkt wie Hebel)
    SP = Vector((PX, PY - 0.2, 1.0))
    stirrer = K.MB()
    W.beam(stirrer, SP, (PX, PY - 0.02, PZ0 + 0.15), 0.045, 0.045, 'wood_light', 3)
    bx(stirrer, (PX, PY - 0.01, PZ0 + 0.17), (0.3, 0.04, 0.05), 'wood_light', 4)
    tape(stirrer, (PX, PY - 0.14, 0.7), (0.06, 0.06, 0.1), 0.0)
    # Dampf: ein paar helle Wuerfel ueber dem Topf
    steam = K.MB()
    for i in range(5):
        a = i * 1.3
        bx(steam, (PX + 0.1 * math.cos(a), PY + 0.1 * math.sin(a), PZ0 + PH + 0.12 + i * 0.13),
           (0.12 - 0.01 * i, 0.12 - 0.01 * i, 0.06), 'steam', 3, rot=a)
    return {'name': 'hand_glue_pot', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('steam', steam, None), ('stirrer', stirrer, tuple(SP))],
        'empties': [('input_point', (TX, 0.0, 0.92)), ('output_point', (PX, PY, PZ0 + PH))],
        'view': dict(VIEW)}


# ================================================================== Lackierstand

def hand_spray_booth():
    rng = random.Random(13)
    body = K.MB()
    HW, HD, HH = 0.95, 0.6, 1.8              # halbe Breite, halbe Tiefe, Hoehe des Rahmens
    # Rahmen aus Latten
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(body, (sx * HW, sy * HD, HH / 2), (0.07, 0.07, HH), 'wood', 3)
            bx(body, (sx * HW, sy * HD, 0.03), (0.16, 0.16, 0.06), 'werk_navy', 3)
    for sy in (-1, 1):
        bx(body, (0, sy * HD, HH - 0.03), (2 * HW, 0.06, 0.06), 'wood_dark', 3)
    for sx in (-1, 1):
        bx(body, (sx * HW, 0, HH - 0.03), (0.06, 2 * HD, 0.06), 'wood_dark', 3)
    # Folien-Waende (blaue Plane) hinten und links, mit Klebeband-Streifen; vorne offen
    bx(body, (0, -HD - 0.01, HH / 2 - 0.05), (2 * HW, 0.012, HH - 0.2), 'tarp_blue', 3)
    bx(body, (-HW - 0.01, 0, HH / 2 - 0.05), (0.012, 2 * HD, HH - 0.2), 'tarp_blue', 4)
    bx(body, (HW + 0.01, 0, HH - 0.35), (0.012, 2 * HD, 0.5), 'tarp_blue', 3)
    for x in (-0.6, -0.1, 0.45, 0.8):
        tape(body, (x, -HD - 0.02, 1.25), (0.07, 0.01, 1.4), 0.0)
    tape(body, (-HW - 0.02, 0.0, 1.45), (0.01, 1.0, 0.07), 0.0)
    tape(body, (HW + 0.02, 0.0, 1.55), (0.01, 0.9, 0.07), 0.0)
    # Dachluecke / Abluftrohr (Ofenrohr) oben hinten
    cyl(body, (0.5, -0.2, HH), (0.5, -0.2, HH + 0.35), 0.1, 'blech', 3, sides=8, cap=False)
    cyl(body, (0.5, -0.2, HH + 0.35), (0.5, -0.2, HH + 0.37), 0.13, 'blech_dark', 3, sides=8)
    # Gitterrost-Boden (Latten) mit Auffangwanne
    bx(body, (0, 0, 0.04), (1.8, 1.1, 0.05), 'wood_dark', 3)
    for i in range(7):
        bx(body, (0, -0.5 + i * 0.167, 0.075), (1.8, 0.09, 0.03), 'wood', 3 + i % 2)
    # Boecke fuer den Stuhl
    for x in (-0.45, 0.45):
        trestle(body, x, 0.0, 0.09, 0.62, 0.5)
    # Lackdosen-Stapel rechts vorn mit Pinsel und Aktenordner als Unterlage
    for i, nm in enumerate(('werk_navy', 'werk_green', 'container_red')):
        folder(body, 1.28, 0.1, i * 0.07, nm, rot=0.2 * i)
    for i in range(3):
        cyl(body, (1.2 + (i % 2) * 0.17, 0.1 + 0.06 * (i // 2), 0.21), (1.2 + (i % 2) * 0.17, 0.1 + 0.06 * (i // 2), 0.36),
            0.07, 'lacquer', 3, sides=8)
        cyl(body, (1.2 + (i % 2) * 0.17, 0.1 + 0.06 * (i // 2), 0.365), (1.2 + (i % 2) * 0.17, 0.1 + 0.06 * (i // 2), 0.375),
            0.075, 'steel', 3, sides=8)
    # Pumpspruehflasche: Tank, Pumpenstange, Schlauch (am Boden), Handgriff
    TXP, TYP = -1.3, 0.2
    cyl(body, (TXP, TYP, 0.03), (TXP, TYP, 0.48), 0.12, 'werk_orange', 3, sides=8)
    cyl(body, (TXP, TYP, 0.48), (TXP, TYP, 0.5), 0.05, 'werk_navy', 3, sides=6)
    cyl(body, (TXP, TYP, 0.5), (TXP, TYP, 0.68), 0.016, 'steel', 4, sides=4)
    bx(body, (TXP, TYP, 0.7), (0.16, 0.04, 0.03), 'werk_navy', 3)
    tape(body, (TXP, TYP - 0.121, 0.3), (0.12, 0.01, 0.05), 0.0)
    # Schlauch von Tank zur Hand: Rohr in Bogen bis zum Pivot
    SP = Vector((-0.95, 0.5, 0.62))
    W.pipe(body, [(TXP + 0.1, TYP + 0.04, 0.4), (TXP + 0.25, TYP + 0.25, 0.1), (-1.05, 0.45, 0.2), (SP.x - 0.02, SP.y, SP.z - 0.2)],
           0.014, 'rubber', 3, sides=4, cap=False)
    # Stuhl (eigener Node), lackiert, auf den Boecken
    chair = K.MB()
    CZ0 = 0.66
    bx(chair, (0, 0, CZ0 + 0.025), (0.5, 0.46, 0.05), 'lacquer', 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(chair, (sx * 0.2, sy * 0.18, CZ0 - 0.1), (0.05, 0.05, 0.2), 'lacquer', 4)
    for sx in (-1, 1):
        bx(chair, (sx * 0.21, -0.2, CZ0 + 0.32), (0.05, 0.05, 0.56), 'lacquer', 4)
    bx(chair, (0, -0.2, CZ0 + 0.52), (0.4, 0.04, 0.1), 'lacquer_shine', 3)
    bx(chair, (0, -0.2, CZ0 + 0.35), (0.4, 0.04, 0.07), 'lacquer', 3)
    # Spritzpistole: Duese und Griff, Pivot am Schlauchende
    spray = K.MB()
    SM = Matrix.Translation(SP)
    bm(spray, SM, (0.07, 0.2, 0.08), 'werk_orange', 3, off=(0, 0.08, 0))
    bm(spray, SM, (0.05, 0.06, 0.2), 'werk_navy', 3, off=(0, 0.0, -0.1))
    cyl(spray, SP + Vector((0, 0.18, 0)), SP + Vector((0, 0.3, 0)), 0.018, 'steel', 4, sides=6)
    return {'name': 'hand_spray_booth', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('chair', chair, None), ('spray', spray, tuple(SP))],
        'empties': [('input_point', (0.0, 0.0, 1.2)), ('output_point', (1.28, 0.1, 0.5))],
        'view': dict(VIEW)}


# ================================================================== Handpresse

def hand_press():
    rng = random.Random(17)
    body = K.MB()
    HW = 0.6                                   # Innenabstand halb
    TOP = 1.55
    # Bodenplatte: Stapel Aktenordner (Unterlage) auf Palettenbrettern
    bx(body, (0, 0, 0.05), (1.7, 0.9, 0.1), 'wood_dark', 3)
    for k in range(3):
        for j in range(2):
            folder(body, -0.4 + k * 0.4, -0.2 + j * 0.4, 0.1, ('werk_navy', 'werk_green', 'container_red', 'werk_orange', 'werk_navy', 'werk_green')[k * 2 + j], rot=0.08 * (k - j))
    # Pfosten, Querhaupt, Spindelmutter
    for s in (-1, 1):
        bx(body, (s * (HW + 0.18), 0, 0.85), (0.16, 0.22, 1.5), 'wood', 3)
        bx(body, (s * (HW + 0.18), 0, 0.04), (0.24, 0.3, 0.08), 'werk_navy', 3)
        for z in (0.5, 1.2):
            W.beam(body, (s * (HW + 0.18), 0.12, z), (s * (HW + 0.18), 0.12, z + 0.07), 0.19, 0.03, 'steel', 4)
    bx(body, (0, 0, TOP - 0.1), (2 * HW + 0.52, 0.26, 0.2), 'wood_dark', 3)
    bx(body, (0, 0, TOP + 0.04), (2 * HW + 0.52, 0.26, 0.08), 'wood', 3)
    cyl(body, (0, 0, TOP - 0.2), (0, 0, TOP + 0.1), 0.1, 'steel', 4, sides=8)           # Mutter
    for s in (-1, 1):
        bx(body, (s * (HW + 0.18), 0.17, 0.9), (0.06, 0.12, 0.4), 'werk_green', 3)
        bx(body, (s * (HW + 0.18), 0.23, 1.1), (0.3, 0.04, 0.05), 'werk_green', 3)
    # Gewichte: Eimer mit Ziegeln und Klebeband am rechten Pfosten
    pail(body, 1.2, 0.3, r0=0.14, r1=0.2, h=0.3, fill='brick')
    tape(body, (1.2, 0.3 - 0.19, 0.15), (0.2, 0.01, 0.06), 0.0)
    pail(body, -1.2, 0.3, r0=0.14, r1=0.2, h=0.3, name='blech_light')
    bx(body, (-1.0, -0.5, 0.15), (0.5, 0.3, 0.3), 'cardboard', 3, rot=0.2)
    tape(body, (-1.0, -0.5, 0.31), (0.06, 0.3, 0.005), 0.2)
    # Zwischenlage zum Leimen (Pressgut): Bretter im Stapel mit Leimkante (eigener Node, bleibt stehen)
    boards = K.MB()
    for i in range(5):
        bx(boards, (0, 0, 0.17 + i * 0.07), (1.0 - 0.02 * (i % 2), 0.55, 0.065), 'wood_light', 2 + i % 3)
        bx(boards, (0.0, 0.28, 0.17 + i * 0.07), (0.98, 0.01, 0.045), 'cream', 3)
    # Pressplatte mit Spindel und Hebelstange (Pivot = Spindelkopf; ruckelt senkrecht)
    PP = Vector((0, 0, 0.55))
    press = K.MB()
    bm(press, Matrix.Translation(PP), (1.1, 0.65, 0.07), 'wood_dark', 3, off=(0, 0, -0.035 + 0.0))
    bm(press, Matrix.Translation(PP), (0.9, 0.5, 0.03), 'wood', 3, off=(0, 0, 0.015 + 0.0))
    cyl(press, PP + Vector((0, 0, 0.03)), (0, 0, TOP - 0.2), 0.045, 'steel', 4, sides=8)
    cyl(press, (0, 0, TOP - 0.4), (0, 0, TOP - 0.38), 0.07, 'steel', 4, sides=8)
    cyl(press, (-0.8, 0, TOP - 0.5), (0.8, 0, TOP - 0.5), 0.028, 'wood_light', 3, sides=6)
    for s in (-1, 1):
        cyl(press, (s * 0.8, 0, TOP - 0.5), (s * 0.84, 0, TOP - 0.5), 0.045, 'werk_orange', 3, sides=6)
    cyl(press, (0, 0, TOP - 0.52), (0, 0, TOP - 0.48), 0.075, 'steel', 3, sides=8)
    tape(press, (0.5, 0.0, TOP - 0.5 + 0.03), (0.1, 0.07, 0.004), 0.0)
    return {'name': 'hand_press', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('boards', boards, None), ('press', press, tuple(PP))],
        'empties': [('input_point', (0.0, 0.0, 0.62)), ('output_point', (0.0, 0.7, 0.2))],
        'view': dict(VIEW)}


# ================================================================== Schoepfsieb

def hand_paper_sieve():
    rng = random.Random(21)
    body = K.MB()
    TZ = 0.75
    # Zwei Boecke tragen einen Holzbottich (Brei), Stuetzbalken, Klebeband
    for x in (-0.5, 0.5):
        trestle(body, x, 0.0, 0.1, 0.52, 0.7, 'wood')
    for s in (-1, 1):
        bx(body, (0, s * 0.2, 0.55), (1.3, 0.06, 0.06), 'wood_dark', 3)
    W.lathe(body, Matrix.Translation((0, 0, 0.55)),
            [(0, 0), (0.42, 0), (0.5, 0.24), (0.5, 0.26), (0.46, 0.26), (0.38, 0.03), (0, 0.03)], 12,
            [C('wood', 3), C('wood', 4), C('wood_dark', 3), C('wood', 3), C('wood_light', 3), C('wood_dark', 3)], phase=0.0)
    cyl(body, (0, 0, 0.55 + 0.16), (0, 0, 0.55 + 0.165), 0.45, 'paper', 3, sides=12)          # Brei
    for z in (0.62, 0.72):                                                                    # Reifen
        cyl(body, (0, 0, z), (0, 0, z + 0.025), 0.5 - (z - 0.55) * 0.02, 'steel', 4, sides=12, cap=False)
    # Aktenordner als Ablage, darauf Pressbrett mit Filzblaettern
    for i, nm in enumerate(('werk_navy', 'werk_green', 'container_red')):
        folder(body, 1.1, 0.3, i * 0.07, nm, rot=0.12 * (i - 1))
    bx(body, (1.1, 0.3, 0.215), (0.34, 0.34, 0.03), 'wood_light', 3)
    for i in range(5):
        bx(body, (1.1, 0.3, 0.245 + i * 0.012), (0.28 - 0.004 * i, 0.22, 0.012), 'doc' if i % 2 == 0 else 'cream', 3, rot=0.04 * i)
    bx(body, (1.1, 0.3, 0.32), (0.26, 0.2, 0.03), 'wood', 3)
    cyl(body, (1.1, 0.3, 0.335), (1.1, 0.3, 0.45), 0.07, 'blech', 3, sides=6)         # Gewicht (Dose)
    tape(body, (1.1, 0.3 - 0.07, 0.4), (0.1, 0.01, 0.06), 0.0)
    # Trockenleine hinten mit Klammern (eigener Node sheets zeigt die Blaetter)
    for s in (-1, 1):
        W.beam(body, (s * 1.0, -0.6, 0.0), (s * 1.0, -0.6, 1.5), 0.06, 0.06, 'wood', 3)
        bx(body, (s * 1.0, -0.6, 0.03), (0.16, 0.2, 0.06), 'werk_navy', 3)
    W.pipe(body, [(-1.0, -0.6, 1.45), (-0.5, -0.6, 1.38), (0.0, -0.6, 1.36), (0.5, -0.6, 1.38), (1.0, -0.6, 1.45)], 0.012, 'chain', 3, sides=4)
    sheets = K.MB()
    for i in range(5):
        x = -0.6 + i * 0.3
        zt = 1.36 + 0.02 * abs(x) * 0.8
        bx(sheets, (x, -0.6, zt - 0.18), (0.22, 0.012, 0.32), 'doc' if i % 2 == 0 else 'paper', 3, rot=0.05 * (i - 2))
        bx(sheets, (x, -0.6, zt - 0.015), (0.03, 0.03, 0.05), 'wood_light', 3)
    # Pressbrett-Zwingen vorn links und Eimer Wasser
    pail(body, -1.05, 0.35, r0=0.14, r1=0.2, h=0.3, fill='water')
    for x in (-0.9, -0.7):
        clamp(body, (x, 0.65, 0.04), 0.16, 'werk_green', axis='x')
    # Schoepfsieb: Holzrahmen mit Drahtnetz, schraeg auf dem Bottich, Pivot am vorderen Griff
    SP = Vector((0.0, 0.52, 0.86))
    sieve = K.MB()
    SM = Matrix.Translation(SP) @ Matrix.Rotation(0.18, 4, 'X')
    for s in (-1, 1):
        bm(sieve, SM, (0.06, 0.8, 0.06), 'wood_light', 3, off=(s * 0.37, -0.4, 0))
    for s in (0, 1):
        bm(sieve, SM, (0.8, 0.06, 0.06), 'wood_light', 3, off=(0, -0.8 * s, 0))
    bm(sieve, SM, (0.68, 0.68, 0.01), 'fence_grey', 3, off=(0, -0.4, -0.01))
    bm(sieve, SM, (0.06, 0.18, 0.06), 'werk_orange', 3, off=(0.0, 0.12, 0.0))
    tape(sieve, SP + Vector((0.3, -0.15, 0.04)), (0.1, 0.08, 0.004), 0.0)
    return {'name': 'hand_paper_sieve', 'dir': DIR, 'budget': BUDGET, 'parts': [
        ('body', body, None), ('sheets', sheets, None), ('sieve', sieve, tuple(SP))],
        'empties': [('input_point', (0.0, 0.0, 0.75)), ('output_point', (1.1, 0.3, 0.5))],
        'view': dict(VIEW)}


BUILDERS = [hand_sell_hatch, hand_debark_bench, hand_glue_pot, hand_spray_booth, hand_press, hand_paper_sieve]


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    only = [a[5:].split(',') for a in argv if a.startswith('only=')]
    only = only[0] if only else None
    do_export = 'noexport' not in argv
    reports = []
    for b in BUILDERS:
        if only and b.__name__ not in only:
            continue
        r = W.build_model(b(), do_export, True)
        r['name'] = b.__name__
        reports.append(r)
    if do_export and reports:
        write_manifest(reports)
    for r in reports:
        print('TRIS', r['name'], r['tris'], 'size', r['size_xyz'], 'min', r['min_xyz'], 'max', r['max_xyz'])
    if 'sheet' in argv or not only:
        paths = ['docs/art/werk/base_hand/%s.png' % b.__name__ for b in BUILDERS]
        if all(os.path.exists(os.path.join(W.ROOT, p)) for p in paths):
            W.contact_sheet(paths, os.path.join(W.ART, 'preview_hand_stationen.png'), cols=3)
    print('DONE')


def write_manifest(reports):
    """Fuegt die Eintraege zu assets/models/base/hand/manifest.json hinzu (vorhandene bleiben)."""
    import json
    path = os.path.join(W.MODELS, DIR, 'manifest.json')
    data = json.load(open(path, encoding='utf-8'))
    for r in reports:
        data['models'][r['name']] = {k: r[k] for k in ('tris', 'size_xyz', 'min_xyz', 'max_xyz', 'empties', 'actions', 'pivots')
                                      if k in r}
        data['models'][r['name']].setdefault('actions', [])
    data['generated_by'] = 'tools/blender/basis_a2.py, tools/blender/basis_hand2.py'
    data['models'] = dict(sorted(data['models'].items()))
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, indent=1)
        f.write('\n')


main()
