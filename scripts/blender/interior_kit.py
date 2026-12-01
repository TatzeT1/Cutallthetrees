"""Cut All the Trees - Interior-Kit (CC0, eigene Arbeit, prozedural).

Begehbare Varianten der Werkssiedlungs- und Basislager-Gebaeude plus kletterbarer Wachturm.

Aufruf (aus dem Repo-Wurzelverzeichnis, headless):
    blender -b --factory-startup -P scripts/blender/interior_kit.py -- assets/models/interiors docs/art
Optionen nach den Pfaden: noexport, nopreview, only=<id,id>, debug=<ordner> (Innenansichten mit
Rueckseiten-Culling zur Kontrolle, nicht fuer das Repo).

Vorgehen je Gebaeude ("<id>_open"):
- Das Aussenmodell kommt unveraendert aus dem bestehenden Generator (tools/blender/town_kit.py,
  scripts/blender/buildings.py). Es wird in seine Einzelteile (Quader, Rohre) zerlegt; nur Teile,
  die den Innenraum oder die Tueroeffnung schneiden, werden per exaktem Boolean ausgehoehlt
  (Innenraum = Aussenkontur minus 0,2 m Wand, Boden auf Tuerschwellenhoehe, Decke geschlossen).
  Die neuen Innenflaechen bekommen ihre Palettenfarbe ueber die UVs des Schneide-Quaders.
- Inneneinrichtung: jedes Moebel ist ein eigenes Objekt (Ursprung am Boden, Front lokal +Y).
  Fensterlaibungen innen, Lampen und Trennwaende liegen in eigenen Objekten.
- Kollision: Empties "col_*" (Anzeige CUBE, Location = Quadermitte, Scale = halbe Ausdehnung,
  nur um Z gedreht), passend zu src/core/wall_boxes.gd. Treppenstufen/Rampen als "col_ramp_*"
  (begehbar, mit Hoehe). Alles zusaetzlich in manifest.json (Godot-Koordinaten).
- LOD "<id>_far": Huelle ohne Innenleben und ohne Kleinteile.

Konventionen wie im uebrigen Kit: Meter, Blender Z oben, Tuer/Front entlang +Y (Godot -Z),
Ursprung wie beim Ausgangsmodell. Godot-Koordinaten = (x, z, -y).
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
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.join(ROOT, 'tools', 'blender'))
import importlib  # noqa: E402

import kahl_lowpoly as K  # noqa: E402
import kahl_kit as KK  # noqa: E402

importlib.reload(K)
importlib.reload(KK)
SMALL_PAL, SMALL_FAM = KK.PAL, list(KK.FAMILIES)
import buildings as BLD  # noqa: E402  (laedt KK neu, kleine Palette)
import town_kit as TK  # noqa: E402    (laedt KK neu und schaltet auf die Bau-Palette)

TMP = os.path.join(ROOT, 'build', 'tmp_interiors')
WALL = 0.2
INTERIOR_BUDGET = 3000

# ------------------------------------------------------------------ Palette / Farbrollen

ROLES_BIG = {
    'white': ('white', 3), 'paper': ('paper', 3), 'metal': ('steel', 4), 'metal_dark': ('steel', 2),
    'chrome': ('chrome', 3), 'wood': ('wood', 3), 'wood_light': ('wood_light', 3), 'wood_dark': ('wood_dark', 3),
    'dark': ('black', 3), 'glass': ('glass', 3), 'red': ('red', 3), 'leaf': ('leaf', 3), 'green': ('green', 3),
    'pot': ('rust', 2), 'accent': ('turq', 3), 'accent2': ('coral', 3), 'navy': ('navy', 3), 'gold': ('gold', 3),
    'gold_light': ('gold_light', 3), 'gold_dark': ('gold_dark', 3), 'screen': ('screen', 3), 'lcd': ('lcd', 3),
    'coffee': ('coffee', 3), 'tire': ('tire', 3), 'water': ('water', 3), 'blue': ('blue', 3),
    'yellow': ('signal', 3), 'orange': ('orange', 3), 'cream': ('cream', 3), 'concrete': ('concrete', 3),
    'oil': ('oil', 3), 'barrel': ('container_blue', 3), 'barrel2': ('container_red', 3),
    'cardboard': ('cardboard', 3), 'light': ('light', 3), 'fabric': ('navy', 4), 'chalk': ('chalk', 3),
    'chalk_white': ('chalk_white', 3), 'pink': ('pink', 3), 'purple': ('purple', 3), 'rubber': ('rubber', 3),
    'brick': ('brick', 3), 'soot': ('soot', 3), 'ember': ('ember', 3),
}
ROLES_SMALL = {
    'white': ('cream', 5), 'paper': ('cream', 6), 'metal': ('grey', 4), 'metal_dark': ('grey', 1),
    'chrome': ('steel', 3), 'wood': ('wood', 3), 'wood_light': ('wood', 5), 'wood_dark': ('wood', 1),
    'dark': ('tire', 3), 'glass': ('glass', 3), 'red': ('red', 3), 'leaf': ('green', 3), 'green': ('green', 3),
    'pot': ('coral', 1), 'accent': ('turq', 3), 'accent2': ('coral', 3), 'navy': ('navy', 3), 'gold': ('yellow', 3),
    'gold_light': ('yellow', 3), 'gold_dark': ('ochre', 2), 'screen': ('navy', 0), 'lcd': ('green', 3),
    'coffee': ('wood', 0), 'tire': ('tire', 3), 'water': ('glass', 3), 'blue': ('navy', 4),
    'yellow': ('yellow', 3), 'orange': ('ochre', 3), 'cream': ('cream', 3), 'concrete': ('grey', 3),
    'oil': ('tire', 3), 'barrel': ('turq', 2), 'barrel2': ('coral', 2), 'cardboard': ('ochre', 4),
    'light': ('light', 3), 'fabric': ('navy', 4), 'chalk': ('navy', 1), 'chalk_white': ('cream', 6),
    'pink': ('coral', 5), 'purple': ('navy', 5), 'rubber': ('tire', 3), 'brick': ('coral', 1),
    'soot': ('tire', 3), 'ember': ('glow', 3),
}
ROLES = ROLES_BIG


def set_palette(big):
    global ROLES
    if big:
        KK.use_big_palette()
        ROLES = ROLES_BIG
    else:
        KK.PAL = SMALL_PAL
        KK.GRID = 8
        KK.FAMILIES = SMALL_FAM
        KK._MATS.clear()
        ROLES = ROLES_SMALL


def cell(role, d=0, emit=False):
    n, s = ROLES[role]
    return KK.C(n, s + d, emit)


def roles_fn(floor, wall, ceil):
    """cell_fn fuer Schneide-Quader: Unterseite -> Boden, Oberseite -> Decke, Rest -> Wand."""
    """floor/wall/ceil: (Palettenname, absolute Helligkeitsstufe) der aktuellen Palette."""
    def fn(n):
        if n.z < -0.5:
            return KK.C(*floor)
        if n.z > 0.5:
            return KK.C(*ceil)
        return KK.C(*wall)
    return fn


# ------------------------------------------------------------------ Grund-Helfer (lokale Koordinaten)

def B(mb, c, s, role, d=0, rot=0.0, emit=False):
    n, sh = ROLES[role]
    KK.box(mb, c, s, n, sh + d, bevel=0, rot=rot, emit=emit)


def BX(mb, x0, x1, y0, y1, z0, z1, role, d=0, emit=False):
    B(mb, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), role, d, emit=emit)


def CY(mb, a, b, r, sides, role, d=0, cap=True, r2=None):
    n, sh = ROLES[role]
    KK.cyl(mb, a, b, r, sides, n, cap=cap, base=sh + d, r2=r2)


def BEAM(mb, a, b, w, dd, role, d=0, x_hint=(1, 0, 0)):
    n, sh = ROLES[role]
    TK.beam(mb, a, b, w, dd, n, sh + d, x_hint=x_hint)


def ICO(mb, c, r, role, d=0, sub=1):
    K.add_shape(mb, K.ico(sub), c, r, None,
                lambda n: cell(role, d + (1 if n.z > 0.45 else 0) - (1 if n.z < -0.45 else 0)), smooth=False)


# ------------------------------------------------------------------ Moebel (Ursprung Boden-Mitte, Front +Y)

def f_desk(mb, w=1.4, dep=0.7, h=0.74, top='wood_light', frame='metal', papers=True):
    """Schreibtisch. Nutzer sitzt auf +Y, Monitor steht hinten (-Y) und schaut nach +Y."""
    B(mb, (0, 0, h - 0.02), (w, dep, 0.04), top)
    for s in (-1, 1):
        B(mb, (s * (w / 2 - 0.04), 0, (h - 0.04) / 2), (0.04, dep - 0.06, h - 0.04), frame)
    B(mb, (0, -dep / 2 + 0.06, 0.45), (w - 0.1, 0.02, 0.4), frame, -1)
    B(mb, (0, -dep / 2 + 0.17, h + 0.07), (0.16, 0.12, 0.14), 'dark')
    B(mb, (0, -dep / 2 + 0.15, h + 0.3), (0.56, 0.04, 0.34), 'dark')
    B(mb, (0, -dep / 2 + 0.172, h + 0.3), (0.5, 0.01, 0.28), 'screen')
    B(mb, (0, 0.08, h + 0.01), (0.42, 0.14, 0.02), 'white', 1)
    if papers:
        B(mb, (w / 2 - 0.25, 0.02, h + 0.03), (0.22, 0.3, 0.06), 'paper')


def f_chair(mb, seat='navy'):
    """Buerostuhl, Lehne auf +Y (Nutzer schaut nach -Y)."""
    B(mb, (0, 0, 0.47), (0.46, 0.44, 0.07), seat)
    B(mb, (0, 0.2, 0.8), (0.42, 0.06, 0.5), seat)
    B(mb, (0, 0.2, 0.55), (0.06, 0.04, 0.12), 'dark')
    CY(mb, (0, 0, 0.08), (0, 0, 0.44), 0.03, 5, 'dark', cap=False)
    B(mb, (0, 0, 0.05), (0.56, 0.06, 0.05), 'dark')
    B(mb, (0, 0, 0.05), (0.06, 0.56, 0.05), 'dark')


def f_filing(mb, drawers=4, h=1.32, role='metal'):
    """Aktenschrank mit Schubladen, Front +Y."""
    B(mb, (0, 0, h / 2), (0.5, 0.6, h), role)
    dh = (h - 0.1) / drawers
    for i in range(drawers):
        z = 0.06 + dh * (i + 0.5)
        B(mb, (0, 0.31, z + dh * 0.22), (0.16, 0.03, 0.03), 'chrome')


def f_cooler(mb):
    """Wasserspender mit umgedrehter Flasche."""
    B(mb, (0, 0, 0.5), (0.32, 0.32, 1.0), 'white')
    B(mb, (0, 0.165, 0.7), (0.24, 0.02, 0.16), 'white', -1)
    B(mb, (-0.05, 0.18, 0.68), (0.03, 0.04, 0.05), 'blue')
    B(mb, (0.05, 0.18, 0.68), (0.03, 0.04, 0.05), 'red')
    B(mb, (0, 0.17, 0.35), (0.2, 0.06, 0.02), 'metal_dark')
    K.add_tube(mb, [(0, 0, 1.0), (0, 0, 1.06), (0, 0, 1.1), (0, 0, 1.42), (0, 0, 1.47)],
               [0.04, 0.12, 0.14, 0.14, 0.11], 6, lambda k, i: cell('water', 1 if i == 3 else 0),
               cap_cell=cell('water', 2))
    CY(mb, (0.2, 0, 0.55), (0.2, 0, 0.8), 0.035, 6, 'white', 2)


def f_flipchart(mb):
    """Flipchart mit steigender Kurve (endet oben ueber dem Blattrand)."""
    for x, y in ((-0.32, -0.05), (0.32, -0.05)):
        BEAM(mb, (x, y, 0), (x * 0.95, y + 0.03, 1.9), 0.035, 0.035, 'metal', x_hint=(1, 0, 0))
    BEAM(mb, (0, -0.55, 0), (0, -0.1, 1.85), 0.035, 0.035, 'metal', x_hint=(1, 0, 0))
    B(mb, (0, 0, 1.38), (0.74, 0.03, 1.0), 'white', -1)
    B(mb, (0, 0.02, 0.86), (0.74, 0.1, 0.03), 'metal')
    B(mb, (0, 0.02, 1.37), (0.68, 0.012, 0.94), 'paper')
    B(mb, (-0.27, 0.03, 1.33), (0.012, 0.012, 0.74), 'dark')
    B(mb, (0.03, 0.03, 0.97), (0.6, 0.012, 0.012), 'dark')
    pts = [(-0.26, 0.98), (-0.12, 1.02), (0.0, 1.09), (0.1, 1.2), (0.18, 1.36), (0.24, 1.6), (0.28, 1.9)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        BEAM(mb, (x0, 0.035, z0), (x1, 0.035, z1), 0.01, 0.035, 'red', x_hint=(0, 1, 0))
    B(mb, (0.28, 0.035, 1.92), (0.08, 0.01, 0.08), 'red', rot=0)


def f_trophy(mb, s=1.0):
    """Pokal "Mitarbeiter des Monats" als reine Form: Sockel, leere Plakette, Becher, Henkel, Stern."""
    B(mb, (0, 0, 0.04 * s), (0.18 * s, 0.18 * s, 0.08 * s), 'wood_dark')
    B(mb, (0, 0.091 * s, 0.04 * s), (0.11 * s, 0.004, 0.045 * s), 'gold_light')
    K.add_tube(mb, [(0, 0, 0.08 * s), (0, 0, 0.12 * s), (0, 0, 0.18 * s), (0, 0, 0.22 * s), (0, 0, 0.33 * s),
                    (0, 0, 0.36 * s)], [0.05 * s, 0.02 * s, 0.02 * s, 0.05 * s, 0.09 * s, 0.1 * s], 6,
               lambda k, i: cell('gold', 1 if i >= 3 else 0), cap_cell=cell('gold_dark'))
    for sx in (-1, 1):
        B(mb, (sx * 0.12 * s, 0, 0.29 * s), (0.03 * s, 0.025 * s, 0.09 * s), 'gold')
    ICO(mb, (0, 0, 0.4 * s), (0.04 * s, 0.015 * s, 0.04 * s), 'gold_light', 0, sub=0)


def f_shredder(mb):
    """Aktenvernichter, ueberquellend."""
    B(mb, (0, 0, 0.3), (0.42, 0.32, 0.6), 'dark')
    B(mb, (0, 0, 0.66), (0.44, 0.34, 0.12), 'metal')
    B(mb, (0.12, 0.17, 0.68), (0.06, 0.01, 0.03), 'lcd', emit=False)
    for i, (x, y) in enumerate(((-0.1, 0.0), (0.0, 0.04), (0.08, -0.04), (-0.04, -0.06))):
        B(mb, (x, y, 0.82), (0.025, 0.004, 0.22 - 0.03 * i), 'paper', rot=0.3 * i)
    ICO(mb, (0.1, 0.28, 0.08), (0.28, 0.2, 0.1), 'paper', 0, sub=0)
    ICO(mb, (-0.22, 0.16, 0.06), (0.16, 0.14, 0.07), 'paper', 0, sub=0)


def f_plant(mb, h=1.2):
    K.add_tube(mb, [(0, 0, 0), (0, 0, 0.36)], [0.16, 0.2], 6, lambda k, i: cell('pot'), cap_start_cell=cell('pot', -1))
    B(mb, (0, 0, 0.35), (0.3, 0.3, 0.02), 'wood_dark', -1)
    CY(mb, (0, 0, 0.36), (0, 0, h * 0.6), 0.025, 4, 'wood_dark', cap=False)
    ICO(mb, (0, 0, h * 0.72), (0.3, 0.3, 0.34), 'leaf', 0, sub=0)
    ICO(mb, (0.08, 0.05, h * 0.9), (0.2, 0.2, 0.22), 'leaf', 1, sub=0)


def f_counter(mb, w=2.4, dep=0.6, h=1.05, body='accent', top='wood_light'):
    """Tresen: Kundenseite +Y."""
    B(mb, (0, 0, 0.05), (w - 0.06, dep - 0.08, 0.1), 'dark')
    B(mb, (0, 0, (h - 0.04) / 2 + 0.05), (w, dep, h - 0.14), body)
    B(mb, (0, 0.04, h - 0.02), (w + 0.06, dep + 0.12, 0.04), top)
    B(mb, (0, dep / 2 + 0.005, h * 0.55), (w - 0.1, 0.01, 0.06), body, 2)


def f_table(mb, w=1.8, dep=0.8, h=0.75, top='wood_light', leg='metal'):
    B(mb, (0, 0, h - 0.02), (w, dep, 0.04), top)
    for sx in (-1, 1):
        for sy in (-1, 1):
            B(mb, (sx * (w / 2 - 0.08), sy * (dep / 2 - 0.08), (h - 0.04) / 2), (0.05, 0.05, h - 0.04), leg)


def f_bench(mb, w=1.8, dep=0.32, h=0.45, top='wood', leg='metal'):
    B(mb, (0, 0, h - 0.025), (w, dep, 0.05), top)
    for sx in (-1, 1):
        B(mb, (sx * (w / 2 - 0.12), 0, (h - 0.05) / 2), (0.05, dep - 0.06, h - 0.05), leg)


def f_coffee_machine(mb):
    """Grosse Kaffeemaschine (Thermoskannen-Station), Front +Y."""
    B(mb, (0, 0, 0.02), (0.5, 0.36, 0.04), 'metal_dark')
    B(mb, (0, -0.1, 0.36), (0.5, 0.16, 0.72), 'metal')
    B(mb, (0, 0.02, 0.66), (0.5, 0.4, 0.12), 'metal')
    B(mb, (0.16, 0.225, 0.66), (0.1, 0.01, 0.05), 'lcd')
    for x in (-0.12, 0.12):
        K.add_tube(mb, [(x, 0.05, 0.04), (x, 0.05, 0.3), (x, 0.05, 0.34)], [0.07, 0.07, 0.04], 8,
                   lambda k, i: cell('chrome' if i == 0 else 'dark'), cap_cell=cell('dark'))
        B(mb, (x, 0.05, 0.585), (0.04, 0.04, 0.03), 'dark')
    CY(mb, (-0.36, 0.1, 0.0), (-0.36, 0.1, 0.1), 0.045, 6, 'white', 1)


def f_tray_stack(mb):
    for i in range(5):
        B(mb, (0, 0, 0.012 + i * 0.022), (0.46, 0.34, 0.02), 'accent2' if i % 2 else 'accent', 1)


def f_register(mb):
    """Kasse: Schublade, Tastenfeld, schraeger Bildschirm (zeigt nach +Y = Kassierer)."""
    B(mb, (0, 0, 0.05), (0.4, 0.4, 0.1), 'dark')
    B(mb, (0, 0.06, 0.12), (0.34, 0.22, 0.04), 'metal', 1)
    B(mb, (0, -0.12, 0.2), (0.05, 0.05, 0.18), 'dark')
    KK.box_m(mb, Matrix.Translation((0, -0.12, 0.33)) @ Matrix.Rotation(-0.35, 4, 'X'), (0.3, 0.03, 0.2),
             ROLES['dark'][0], ROLES['dark'][1], bevel=0)
    KK.box_m(mb, Matrix.Translation((0, -0.104, 0.33)) @ Matrix.Rotation(-0.35, 4, 'X'), (0.26, 0.005, 0.16),
             ROLES['lcd'][0], ROLES['lcd'][1], bevel=0)


def f_workbench(mb, w=2.4, dep=0.75, h=0.9, pegboard=True):
    """Werkbank mit Schraubstock, Ablage und Lochwand (Werkzeug-Silhouetten), Front +Y."""
    B(mb, (0, 0, h - 0.04), (w, dep, 0.08), 'wood')
    for sx in (-1, 1):
        for sy in (-1, 1):
            B(mb, (sx * (w / 2 - 0.06), sy * (dep / 2 - 0.06), (h - 0.08) / 2), (0.06, 0.06, h - 0.08), 'metal_dark')
    B(mb, (0, 0, 0.2), (w - 0.1, dep - 0.1, 0.03), 'wood', -1)
    B(mb, (w / 2 - 0.3, dep / 2 - 0.08, h + 0.07), (0.2, 0.16, 0.14), 'accent', -1)
    B(mb, (w / 2 - 0.3, dep / 2 + 0.02, h + 0.06), (0.04, 0.08, 0.04), 'chrome')
    B(mb, (-0.4, 0.05, h + 0.06), (0.36, 0.2, 0.12), 'accent2')   # Werkzeugkiste
    B(mb, (-0.4, 0.05, h + 0.125), (0.1, 0.04, 0.02), 'dark')
    if pegboard:
        B(mb, (0, -dep / 2 + 0.02, h + 0.75), (w - 0.1, 0.03, 1.1), 'wood_light')
        for i, (x, z, sx, sz, r) in enumerate(((-0.8, 1.45, 0.05, 0.4, 'red'), (-0.6, 1.45, 0.05, 0.35, 'metal'),
                                                (-0.4, 1.5, 0.22, 0.05, 'dark'), (0.1, 1.4, 0.05, 0.45, 'accent'),
                                                (0.35, 1.45, 0.3, 0.05, 'metal'), (0.75, 1.35, 0.12, 0.3, 'yellow'))):
            B(mb, (x, -dep / 2 + 0.045, z), (sx, 0.02, sz), r)


def f_tire_stack(mb, n=4, r=0.34, hh=0.22):
    for i in range(n):
        z0 = i * hh
        top = i == n - 1
        CY(mb, (0, 0, z0 + 0.01), (0, 0, z0 + hh - 0.01), r, 8, 'tire', cap=top)
        if not top:
            CY(mb, (0, 0, z0 + hh - 0.012), (0, 0, z0 + hh + 0.012), r * 0.82, 8, 'tire', -1, cap=False)
    CY(mb, (0, 0, n * hh), (0, 0, n * hh + 0.006), r * 0.55, 10, 'metal_dark', cap=True)


def f_barrel(mb, role='barrel'):
    CY(mb, (0, 0, 0), (0, 0, 0.88), 0.29, 10, role, cap=True)
    for z in (0.3, 0.6):
        CY(mb, (0, 0, z - 0.015), (0, 0, z + 0.015), 0.3, 10, role, -1, cap=False)
    CY(mb, (0.15, 0.05, 0.88), (0.15, 0.05, 0.91), 0.035, 6, 'metal_dark')


def f_puddle(mb, rx=0.6, ry=0.45):
    rings = K.add_tube(mb, [(0, 0, 0.0), (0, 0, 0.008)], [rx, rx], 9, lambda k, i: cell('oil'))
    K.add_disc(mb, rings[-1], (0, 0, 0.008), (0, 0, -1), [], cell('oil'))
    for v in range(len(mb.v)):
        mb.v[v].y *= ry / rx


def f_shelf(mb, w=1.8, dep=0.45, h=2.0, levels=4, goods='mixed', seed=0):
    """Regal mit Ware. goods: mixed, binders, cans, parts, cigs."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            B(mb, (sx * (w / 2 - 0.025), sy * (dep / 2 - 0.025), h / 2), (0.05, 0.05, h), 'metal_dark')
    pal = {'mixed': ['accent2', 'accent', 'yellow', 'cardboard', 'green', 'blue'],
           'binders': ['navy', 'red', 'navy', 'accent', 'navy', 'yellow'],
           'cans': ['red', 'red', 'red', 'red', 'red', 'red'],
           'parts': ['cardboard', 'metal', 'cardboard', 'barrel', 'cardboard', 'yellow'],
           'cigs': ['white', 'red', 'white', 'gold', 'white', 'navy']}[goods]
    k = seed
    for i in range(levels):
        z = 0.1 + i * (h - 0.15) / levels
        B(mb, (0, 0, z), (w - 0.02, dep, 0.03), 'metal')
        if i == levels - 1 and goods != 'cigs' and h > 1.6:
            pass
        n = 2 if w < 2.1 else 3
        gw = (w - 0.12) / n
        for j in range(n):
            gh = (h - 0.15) / levels * (0.55 + 0.25 * ((k * 7) % 3) / 2)
            x = -w / 2 + 0.06 + gw * (j + 0.5)
            B(mb, (x, 0.02, z + 0.015 + gh / 2), (gw - 0.04, dep - 0.08, gh), pal[k % len(pal)])
            k += 1
    B(mb, (0, 0, h - 0.02), (w - 0.02, dep, 0.03), 'metal')


def f_gondola(mb, w=2.0, dep=0.7, h=1.45):
    """Doppelseitiges Ladenregal (Gondel) mit Ware auf beiden Seiten."""
    B(mb, (0, 0, 0.06), (w, dep, 0.12), 'dark')
    B(mb, (0, 0, h / 2), (w, 0.06, h), 'white', -1)
    B(mb, (0, 0, h + 0.03), (w + 0.04, 0.12, 0.06), 'accent2')
    cols = ['red', 'yellow', 'accent', 'green', 'cardboard', 'blue', 'accent2', 'white']
    k = 0
    for s in (-1, 1):
        for i in range(3):
            z = 0.12 + i * 0.42
            B(mb, (0, s * (dep / 4 + 0.02), z + 0.015), (w - 0.04, dep / 2 - 0.06, 0.03), 'metal')
            for j in range(4):
                x = -w / 2 + 0.06 + (w - 0.12) * (j + 0.5) / 4
                gh = 0.22 + 0.06 * ((k * 5) % 3)
                B(mb, (x, s * (dep / 4 + 0.03), z + 0.03 + gh / 2), ((w - 0.12) / 4 - 0.05, dep / 2 - 0.14, gh),
                  cols[k % len(cols)])
                k += 1


def f_fridge(mb, w=0.8, dep=0.7, h=2.0):
    """Getraenke-Kuehlschrank mit Glastuer, Flaschenreihen und Leuchtkopf, Front +Y."""
    B(mb, (0, 0, h / 2), (w, dep, h), 'white')
    B(mb, (0, dep / 2 + 0.01, (h - 0.25) / 2 + 0.05), (w - 0.1, 0.02, h - 0.35), 'glass')
    cols = ['red', 'green', 'accent', 'orange', 'blue']
    for i in range(5):
        z = 0.2 + i * 0.32
        B(mb, (0, dep / 2 + 0.024, z + 0.11), (w - 0.18, 0.008, 0.2), cols[i % len(cols)], 1)
        B(mb, (0, dep / 2 + 0.024, z), (w - 0.14, 0.008, 0.02), 'chrome')
    B(mb, (w / 2 - 0.08, dep / 2 + 0.04, h * 0.5), (0.03, 0.04, 0.5), 'chrome')
    B(mb, (0, dep / 2 + 0.012, h - 0.12), (w - 0.06, 0.02, 0.16), 'light', emit=True)


def f_can_display(mb):
    """Pyramide aus identischen Oeldosen auf Pappaufsteller."""
    B(mb, (0, 0, 0.2), (0.8, 0.5, 0.4), 'cardboard')
    B(mb, (0, 0.255, 0.2), (0.6, 0.01, 0.25), 'accent2')
    for row, n in enumerate((4, 3, 2, 1)):
        for j in range(n):
            x = (j - (n - 1) / 2) * 0.18
            CY(mb, (x, 0, 0.4 + row * 0.2), (x, 0, 0.58 + row * 0.2), 0.075, 6, 'yellow', cap=True)


def f_kitchen_line(mb, w=4.0, dep=0.62, h=0.9):
    """Kuechenzeile: Unterschraenke, Edelstahlplatte, Herd, Spuele, Dunstabzug, Front +Y."""
    B(mb, (0, -0.02, (h - 0.04) / 2), (w, dep - 0.04, h - 0.04), 'white', -1)
    B(mb, (0, 0, h - 0.02), (w + 0.02, dep, 0.04), 'chrome')
    n = max(2, int(w / 0.6))
    for i in range(n):
        x = -w / 2 + w * (i + 0.5) / n
        B(mb, (x, dep / 2 - 0.035, (h - 0.1) / 2 + 0.05), (w / n - 0.03, 0.01, h - 0.2), 'white', 1)
        B(mb, (x, dep / 2 - 0.02, h - 0.17), (0.12, 0.02, 0.02), 'chrome', -1)
    B(mb, (-w / 4, -0.02, h + 0.005), (0.6, 0.5, 0.012), 'dark')
    for dx in (-0.14, 0.14):
        for dy in (-0.12, 0.1):
            CY(mb, (-w / 4 + dx, -0.02 + dy, h + 0.012), (-w / 4 + dx, -0.02 + dy, h + 0.02), 0.09, 6, 'metal_dark')
    B(mb, (w / 4, -0.02, h - 0.03), (0.5, 0.36, 0.06), 'metal_dark')
    B(mb, (w / 4, -0.22, h + 0.12), (0.03, 0.03, 0.24), 'chrome')
    K.add_tube(mb, [(-w / 4, -dep / 2 + 0.25, h + 1.0), (-w / 4, -dep / 2 + 0.25, h + 1.25),
                    (-w / 4, -dep / 2 + 0.25, h + 1.6)], [0.42, 0.12, 0.12], 4,
               lambda k, i: cell('chrome', -1 if i == 0 else 0), phase=math.pi / 4,
               cap_start_cell=cell('metal_dark'))


def f_stove(mb):
    """Kanonenofen mit Rohr bis zur Decke (Hoehe ueber Kwarg in place)."""
    CY(mb, (0, 0, 0), (0, 0, 0.9), 0.24, 8, 'soot', cap=True)
    B(mb, (0, 0.2, 0.4), (0.22, 0.08, 0.2), 'dark')
    B(mb, (0, 0.24, 0.4), (0.14, 0.01, 0.1), 'ember', emit=True)
    CY(mb, (0, 0, 0.9), (0, 0, 2.45), 0.07, 6, 'soot', cap=False)


def f_bunk(mb, levels=3, w=0.9, ln=2.0):
    """Etagenbett mit drei Ebenen (Schichtbetrieb), Laengsachse X, Front +Y."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            B(mb, (sx * (ln / 2 - 0.03), sy * (w / 2 - 0.03), 1.1), (0.06, 0.06, 2.2), 'metal_dark')
    for i in range(levels):
        z = 0.25 + i * 0.72
        B(mb, (0, 0, z), (ln - 0.04, w - 0.04, 0.05), 'metal')
        B(mb, (0, 0, z + 0.09), (ln - 0.1, w - 0.1, 0.13), 'blue' if i % 2 else 'white', 1)
        B(mb, (-ln / 2 + 0.25, 0, z + 0.19), (0.3, w - 0.2, 0.08), 'white', 2)
    B(mb, (ln / 2 - 0.03, w / 2 - 0.03, 1.1), (0.06, 0.06, 2.2), 'metal_dark')
    for i in range(1, 6):
        B(mb, (ln / 2 - 0.03, 0, i * 0.36), (0.04, w - 0.06, 0.03), 'metal')


def f_locker(mb, w=0.5, dep=0.5, h=1.85):
    B(mb, (0, 0, h / 2), (w, dep, h), 'metal')
    B(mb, (0, dep / 2 + 0.005, h / 2), (w - 0.06, 0.01, h - 0.08), 'metal', 1)
    for z in (h - 0.12, h - 0.2):
        B(mb, (0, dep / 2 + 0.012, z), (w - 0.16, 0.01, 0.02), 'dark')
    B(mb, (w / 2 - 0.08, dep / 2 + 0.02, h / 2), (0.03, 0.02, 0.12), 'chrome')


def f_sofa(mb, w=1.7, dep=0.85):
    B(mb, (0, 0, 0.22), (w, dep, 0.3), 'accent2', -1)
    B(mb, (0, 0.05, 0.42), (w - 0.3, dep - 0.2, 0.12), 'accent2', 1)
    B(mb, (0, -dep / 2 + 0.1, 0.65), (w, 0.2, 0.6), 'accent2')
    for sx in (-1, 1):
        B(mb, (sx * (w / 2 - 0.1), 0.02, 0.5), (0.2, dep - 0.04, 0.3), 'accent2')
    for sx in (-1, 1):
        B(mb, (sx * (w / 2 - 0.12), 0, 0.035), (0.08, dep - 0.2, 0.07), 'dark')


def f_tv(mb, w=1.0):
    """TV auf Lowboard; der Werkskanal zeigt einen Balken-Chart, der steigt (Front +Y)."""
    B(mb, (0, 0, 0.22), (w + 0.2, 0.4, 0.44), 'wood_dark')
    B(mb, (0, 0, 0.47), (0.2, 0.15, 0.04), 'dark')
    B(mb, (0, 0, 0.55), (0.05, 0.04, 0.14), 'dark')
    B(mb, (0, 0, 0.92), (w, 0.05, 0.6), 'dark')
    B(mb, (0, 0.027, 0.92), (w - 0.06, 0.01, 0.54), 'screen')
    for i, hh in enumerate((0.12, 0.2, 0.3, 0.42)):
        B(mb, (-0.3 + i * 0.2, 0.034, 0.7 + hh / 2), (0.12, 0.006, hh), 'lcd')


def f_pump(mb):
    """Pumpe mit Motor, Grundrahmen und Rohrbogen Richtung Steigrohr (+X)."""
    B(mb, (0, 0, 0.06), (0.5, 0.7, 0.12), 'metal_dark')
    K.add_tube(mb, [(0, -0.3, 0.32), (0, -0.25, 0.32), (0, 0.05, 0.32), (0, 0.1, 0.32)], [0.12, 0.15, 0.15, 0.12], 8,
               lambda k, i: cell('accent', -1 if i != 1 else 0), cap_cell=cell('accent', -2),
               cap_start_cell=cell('accent', -2), ref_up=(0, 0, 1))
    CY(mb, (0, 0.18, 0.12), (0, 0.18, 0.52), 0.16, 8, 'accent2', cap=True)
    for z in (0.22, 0.42):
        CY(mb, (0, 0.18, z - 0.01), (0, 0.18, z + 0.01), 0.17, 8, 'accent2', -1, cap=False)
    K.add_tube(mb, [(0, 0.18, 0.52), (0, 0.18, 0.8), (0.12, 0.18, 0.95), (0.3, 0.18, 0.95)],
               [0.06] * 4, 6, lambda k, i: cell('metal'))
    B(mb, (0.33, 0.18, 0.95), (0.05, 0.16, 0.16), 'metal_dark')


def f_valve(mb, r=0.18):
    """Handrad (8-Eck-Ring mit Speichen), Achse +Y, Mitte bei z=0."""
    pts = [(r * math.cos(2 * math.pi * i / 8), 0, r * math.sin(2 * math.pi * i / 8)) for i in range(8)]
    for i in range(8):
        BEAM(mb, pts[i], pts[(i + 1) % 8], 0.03, 0.03, 'red', x_hint=(0, 1, 0))
    BEAM(mb, pts[0], pts[4], 0.02, 0.02, 'red', -1, x_hint=(0, 1, 0))
    BEAM(mb, pts[2], pts[6], 0.02, 0.02, 'red', -1, x_hint=(0, 1, 0))
    CY(mb, (0, -0.1, 0), (0, 0.03, 0), 0.04, 6, 'metal_dark')


def f_control_panel(mb):
    """Schaltkasten an der Wand (Rueckseite y=0), Front +Y."""
    B(mb, (0, 0.08, 0.0), (0.6, 0.16, 0.8), 'metal')
    B(mb, (0, 0.165, 0.0), (0.54, 0.01, 0.74), 'metal', 1)
    for i, r in enumerate(('red', 'green', 'yellow', 'green')):
        B(mb, (-0.18 + i * 0.12, 0.175, 0.2), (0.06, 0.02, 0.06), r)
    B(mb, (0, 0.175, -0.1), (0.3, 0.01, 0.2), 'lcd')
    CY(mb, (0.18, 0.17, -0.25), (0.18, 0.2, -0.25), 0.05, 6, 'red')


def f_stool(mb):
    CY(mb, (0, 0, 0.6), (0, 0, 0.65), 0.18, 8, 'wood', cap=True)
    for i in range(3):
        a = 2 * math.pi * i / 3
        BEAM(mb, (0.14 * math.cos(a), 0.14 * math.sin(a), 0), (0.08 * math.cos(a), 0.08 * math.sin(a), 0.6),
             0.03, 0.03, 'metal_dark', x_hint=(0, 0, 1))


def f_lumber_rack(mb, w=2.8, dep=1.0, h=3.0, levels=3):
    """Kragarmregal mit Brettern (Holzhandel), Front +Y, Ruecken bei -Y."""
    for x in (-w / 2 + 0.1, 0, w / 2 - 0.1):
        B(mb, (x, -dep / 2 + 0.08, h / 2), (0.14, 0.14, h), 'yellow', -1)
        B(mb, (x, 0, 0.05), (0.14, dep, 0.1), 'yellow', -1)
        for i in range(levels):
            z = 0.25 + i * (h - 0.4) / levels + 0.6
            B(mb, (x, 0.04, z), (0.1, dep - 0.1, 0.08), 'metal_dark')
    for i in range(levels):
        z = 0.25 + i * (h - 0.4) / levels + 0.64
        for j in range(3):
            B(mb, (0, -0.25 + j * 0.27, z + 0.06 + 0.04 * (j % 2)), (w - 0.05, 0.24, 0.1 + 0.08 * (j % 2)),
              'wood_light', (j + i) % 2)
    B(mb, (0, 0.0, 0.15), (w - 0.2, dep - 0.2, 0.1), 'wood_light', 1)


def f_pallet_boards(mb, w=1.2, dep=1.0, layers=4):
    B(mb, (0, 0, 0.07), (w, dep, 0.14), 'wood_dark', 1)
    for i in range(layers):
        z = 0.14 + i * 0.12
        B(mb, (0, 0, z + 0.05), (w - 0.02, dep - 0.04, 0.1), 'wood_light', i % 2)
        if i < layers - 1:
            for x in (-w / 3, w / 3):
                B(mb, (x, 0, z + 0.11), (0.05, dep - 0.04, 0.02), 'wood_dark')


def f_compressor(mb):
    K.add_tube(mb, [(-0.45, 0, 0.32), (-0.4, 0, 0.32), (0.4, 0, 0.32), (0.45, 0, 0.32)], [0.17, 0.22, 0.22, 0.17], 8,
               lambda k, i: cell('accent2'), cap_cell=cell('accent2', -1), cap_start_cell=cell('accent2', -1),
               ref_up=(0, 0, 1))
    B(mb, (0.05, 0, 0.62), (0.4, 0.3, 0.2), 'metal_dark')
    CY(mb, (-0.15, 0, 0.55), (-0.15, 0, 0.78), 0.08, 6, 'metal')
    for x in (-0.35, 0.35):
        CY(mb, (x, -0.17, 0.08), (x, 0.17, 0.08), 0.08, 8, 'tire')
    K.add_tube(mb, [(0.3, 0.1, 0.6), (0.5, 0.3, 0.3), (0.3, 0.5, 0.05)], [0.02] * 3, 4, lambda k, i: cell('dark'))


def f_suggestion_box(mb):
    """Kummerkasten an der Wand, mit zwei gekreuzten Brettern zugenagelt (Rueckseite y=0)."""
    B(mb, (0, 0.12, 0), (0.36, 0.24, 0.42), 'wood')
    B(mb, (0, 0.12, 0.215), (0.2, 0.03, 0.01), 'dark')
    for a in (0.6, -0.6):
        KK.box_m(mb, Matrix.Translation((0, 0.25, 0)) @ Matrix.Rotation(a, 4, 'Y'), (0.56, 0.02, 0.08),
                 ROLES['wood_light'][0], ROLES['wood_light'][1], bevel=0)
    for x, z in ((-0.17, 0.12), (0.17, 0.12), (-0.17, -0.12), (0.17, -0.12)):
        B(mb, (x, 0.265, z), (0.02, 0.01, 0.02), 'metal_dark')


def f_clock(mb, r=0.2):
    """Wanduhr (Rueckseite y=0), Zeiger auf kurz vor Feierabend."""
    rings = K.add_tube(mb, [(0, 0, 0), (0, 0.05, 0)], [r, r], 12, lambda k, i: cell('dark'), ref_up=(0, 0, 1))
    K.add_disc(mb, rings[-1], (0, 0.05, 0), (0, -1, 0), [(0.88, cell('dark'))], cell('white', 2))
    BEAM(mb, (0, 0.055, 0), (0, 0.055, r * 0.75), 0.02, 0.01, 'dark', x_hint=(1, 0, 0))
    BEAM(mb, (0, 0.058, 0), (-r * 0.45, 0.058, r * 0.25), 0.025, 0.01, 'dark', x_hint=(0, 0, 1))


def f_frame(mb, w=0.8, h=0.6, motif='arrow'):
    """Bilderrahmen an der Wand (Rueckseite y=0): Motivationsbild (Pfeil nach oben) oder Firmensitz."""
    B(mb, (0, 0.015, 0), (w, 0.03, h), 'wood_dark')
    B(mb, (0, 0.032, 0), (w - 0.08, 0.005, h - 0.08), 'paper')
    if motif == 'arrow':
        BEAM(mb, (-w * 0.3, 0.037, -h * 0.25), (w * 0.25, 0.037, h * 0.22), 0.004, 0.05, 'accent', x_hint=(0, 1, 0))
        B(mb, (w * 0.27, 0.037, h * 0.24), (0.1, 0.004, 0.1), 'accent', rot=0)
        B(mb, (0, 0.036, -h * 0.33), (w - 0.16, 0.003, 0.02), 'navy')
    else:  # Firmensitz: Hochhaus-Silhouette vor Himmel
        B(mb, (0, 0.035, 0.0), (w - 0.1, 0.003, h - 0.1), 'water')
        B(mb, (0, 0.038, -h * 0.05), (w * 0.22, 0.004, h * 0.62), 'navy')
        B(mb, (w * 0.2, 0.038, -h * 0.15), (w * 0.14, 0.004, h * 0.42), 'navy', 1)
        B(mb, (0, 0.04, h * 0.28), (w * 0.12, 0.004, 0.03), 'gold')


def f_calendar(mb):
    B(mb, (0, 0.006, 0), (0.36, 0.012, 0.5), 'white', 2)
    B(mb, (0, 0.014, 0.14), (0.32, 0.004, 0.18), 'accent')
    for i in range(4):
        B(mb, (0, 0.014, -0.04 - i * 0.05), (0.28, 0.003, 0.03), 'white', 1)
    B(mb, (0.06, 0.017, -0.14), (0.045, 0.003, 0.04), 'red')


def f_chalkboard(mb, w=1.2, h=0.8):
    B(mb, (0, 0.015, 0), (w, 0.03, h), 'wood_dark')
    B(mb, (0, 0.032, 0), (w - 0.08, 0.005, h - 0.08), 'chalk')
    for i in range(4):   # Gekritzel ohne Text: nur Linien
        B(mb, (-w * 0.12 + 0.04 * (i % 2), 0.036, h * 0.25 - i * 0.14), (w * 0.55 - 0.08 * i, 0.003, 0.02), 'chalk_white')


def f_ceiling_lamp(mb, kind='panel'):
    """Lampe; Ursprung an der Decke (z=0), haengt nach unten."""
    if kind == 'panel':
        B(mb, (0, 0, -0.03), (0.62, 0.62, 0.06), 'white', 1)
        B(mb, (0, 0, -0.065), (0.54, 0.54, 0.01), 'light', emit=True)
    else:  # Hallenstrahler an Seil
        CY(mb, (0, 0, -0.9), (0, 0, 0), 0.012, 4, 'dark', cap=False)
        K.add_tube(mb, [(0, 0, -0.9), (0, 0, -1.0), (0, 0, -1.25)], [0.06, 0.12, 0.32], 8,
                   lambda k, i: cell('metal', -1), cap_start_cell=cell('metal'))
        CY(mb, (0, 0, -1.27), (0, 0, -1.24), 0.28, 8, 'light', cap=True)


def f_scale(mb):
    """Plattformwaage (Holzhandel)."""
    B(mb, (0, 0, 0.04), (0.5, 0.4, 0.08), 'metal')
    B(mb, (0, -0.15, 0.3), (0.05, 0.05, 0.45), 'metal_dark')
    B(mb, (0, -0.15, 0.55), (0.24, 0.06, 0.14), 'dark')
    B(mb, (0, -0.118, 0.55), (0.18, 0.004, 0.08), 'lcd')


def f_jack(mb):
    """Hubwagen."""
    for x in (-0.18, 0.18):
        B(mb, (x, 0.3, 0.04), (0.16, 1.1, 0.07), 'red')
    B(mb, (0, -0.3, 0.2), (0.5, 0.15, 0.3), 'red', -1)
    BEAM(mb, (0, -0.32, 0.3), (0, -0.6, 1.1), 0.04, 0.04, 'dark', x_hint=(1, 0, 0))
    B(mb, (0, -0.62, 1.12), (0.28, 0.04, 0.06), 'dark')


def f_coat_rack(mb):
    CY(mb, (0, 0, 0), (0, 0, 1.75), 0.025, 5, 'wood_dark', cap=False)
    CY(mb, (0, 0, 0), (0, 0, 0.03), 0.18, 6, 'wood_dark', cap=True)
    B(mb, (0.08, 0, 1.52), (0.2, 0.3, 0.45), 'orange')   # Warnweste am Haken
    B(mb, (0.08, 0.151, 1.48), (0.18, 0.004, 0.04), 'chrome')


def f_partition(mb, segs, z0, z1, t=0.12, role='white'):
    """Trennwand-Stuecke in Weltkoordinaten: segs = [(x0, x1, y0, y1, za, zb)] (za/zb optional)."""
    for sg in segs:
        x0, x1, y0, y1 = sg[:4]
        za = sg[4] if len(sg) > 4 else z0
        zb = sg[5] if len(sg) > 5 else z1
        BX(mb, x0, x1, y0, y1, za, zb, role)


# ------------------------------------------------------------------ Szenen-Helfer

def purge():
    KK.clear_scene()
    for coll in (bpy.data.materials, bpy.data.images):
        for d in list(coll):
            coll.remove(d)
    KK._MATS.clear()


def link(obj):
    if obj.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def bbox_world(o):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]


def local_bbox(o):
    vs = [v.co for v in o.data.vertices]
    return ([min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)])


def to_godot(p):
    return [round(p[0], 3), round(p[2], 3), round(-p[1], 3)]


def make_cutter(name, bx, fn):
    x0, x1, y0, y1, z0, z1 = bx
    mb = K.MB()
    K.add_box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), fn)
    o = KK.build(mb, name)
    o.hide_render = True
    o.display_type = 'WIRE'
    return o


def deselect_all():
    for o in list(bpy.context.scene.objects):
        if o is not None:
            o.select_set(False)


def separate_loose(obj):
    deselect_all()
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.separate(type='LOOSE')
    bpy.ops.object.mode_set(mode='OBJECT')
    return [o for o in bpy.context.view_layer.objects if o.select_get()]


def join(objs, name):
    deselect_all()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    with bpy.context.temp_override(active_object=objs[0], object=objs[0], selected_objects=objs,
                                   selected_editable_objects=objs):
        bpy.ops.object.join()
    o = objs[0]
    o.name = name
    o.data.name = name
    return o


def _overlap(a0, a1, b0, b1, eps=1e-4):
    return all(min(a1[i], b1[i]) - max(a0[i], b0[i]) > eps for i in range(3))


def _inside(a0, a1, b0, b1, eps=2e-3):
    return all(a0[i] >= b0[i] - eps and a1[i] <= b1[i] + eps for i in range(3))


def hollow(obj, cavities, doors, protect=None, far_min=(0.6, 0.12)):
    """Hoehlt das Aussenmodell aus. cavities/doors: Liste (box, cell_fn). Gibt (Mesh huelle, Mesh far,
    Statistik) zurueck; obj.data wird durch die Huelle ersetzt.
    - Teile, die einen Schneide-Quader schneiden, werden per exaktem Boolean ausgeschnitten.
    - Teile ganz im Innenraum bleiben (Bodenmarkierungen), Teile ganz in der Tueroeffnung fallen weg
      (Tuerblatt-Attrappen, Klinken).
    - far: nur Teile, deren groesste Kante >= far_min[0] und mittlere Kante >= far_min[1] ist."""
    tmp = bpy.data.objects.new('_hollow_tmp', obj.data.copy())
    link(tmp)
    parts = separate_loose(tmp)
    cuts = []
    for i, (bx, fn) in enumerate(cavities):
        cuts.append(('cav', bx, make_cutter('_cut_cav%d' % i, bx, fn)))
    for i, (bx, fn) in enumerate(doors):
        cuts.append(('door', bx, make_cutter('_cut_door%d' % i, bx, fn)))
    keep, far, stats = [], [], {'parts': len(parts), 'cut': 0, 'removed': 0}
    for p in parts:
        lo, hi = local_bbox(p)
        dims = sorted(hi[i] - lo[i] for i in range(3))
        small = dims[2] < far_min[0] or dims[1] < far_min[1]
        if protect and protect(lo, hi):
            keep.append(p)
            if not small:
                far.append(p)
            continue
        use, dead = [], False
        for kind, bx, co in cuts:
            b0, b1 = (bx[0], bx[2], bx[4]), (bx[1], bx[3], bx[5])
            if not _overlap(lo, hi, b0, b1):
                continue
            if _inside(lo, hi, b0, b1):
                if kind == 'door':
                    dead = True
                    break
                continue
            use.append(co)
        if dead:
            stats['removed'] += 1
            bpy.data.objects.remove(p, do_unlink=True)
            continue
        if use:
            for co in use:
                m = p.modifiers.new('cut', 'BOOLEAN')
                m.operation = 'DIFFERENCE'
                m.solver = 'EXACT'
                m.object = co
                try:
                    m.material_mode = 'INDEX'
                except Exception:
                    pass
            dg = bpy.context.evaluated_depsgraph_get()
            nm = bpy.data.meshes.new_from_object(p.evaluated_get(dg))
            p.modifiers.clear()
            old = p.data
            p.data = nm
            bpy.data.meshes.remove(old)
            stats['cut'] += 1
        keep.append(p)
        if not small:
            far.append(p)
    far_copies = []
    for p in far:
        c = p.copy()
        c.data = p.data.copy()
        link(c)
        far_copies.append(c)
    far_obj = join(far_copies, '_far_tmp')
    shell = join(keep, '_shell_tmp')
    for _, _, co in cuts:
        bpy.data.objects.remove(co, do_unlink=True)
    old = obj.data
    obj.data = shell.data
    bpy.data.objects.remove(shell, do_unlink=True)
    if old.users == 0:
        bpy.data.meshes.remove(old)
    far_me = far_obj.data
    bpy.data.objects.remove(far_obj, do_unlink=True)
    return far_me, stats


# ------------------------------------------------------------------ Innenraum-Sammler

class Room:
    """Sammelt Moebel-Objekte, Kollisionsquader, Begehflaechen und Empties eines Modells."""

    def __init__(self, floor_z):
        self.F = floor_z
        self.objs = []
        self.cols = []      # (name, center(blender), half(blender), yaw)
        self.walk = []      # dict
        self.empties = {}   # name -> (loc, rot_z)
        self.lights = []
        self.trim = K.MB()  # Fensterlaibungen innen, Wand-Attrappen
        self._n = {}

    def uname(self, kind):
        self._n[kind] = self._n.get(kind, 0) + 1
        return '%s_%d' % (kind, self._n[kind])

    def add(self, kind, fn, x, y, z=None, rot=0.0, col=True, pad=0.0, **kw):
        mb = K.MB()
        fn(mb, **kw)
        name = self.uname(kind)
        o = KK.build(mb, name)
        o.location = (x, y, self.F if z is None else z)
        o.rotation_euler = (0, 0, rot)
        self.objs.append(o)
        if col:
            lo, hi = local_bbox(o)
            c = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, 0))
            c = Matrix.Rotation(rot, 3, 'Z') @ c
            zc = o.location.z + (lo[2] + hi[2]) / 2
            self.cols.append(('col_' + name, (x + c.x, y + c.y, zc),
                              ((hi[0] - lo[0]) / 2 + pad, (hi[1] - lo[1]) / 2 + pad, (hi[2] - lo[2]) / 2), rot))
        return o

    def col(self, name, x0, x1, y0, y1, z0, z1, yaw=0.0):
        self.cols.append(('col_' + name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
                          ((x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2), yaw))

    def walk_rect(self, name, x0, x1, y0, y1, z0, z1=None, rise_dir=None, empty=True):
        """Begehbare Flaeche. z0 = Hoehe; bei Rampen z0 am Anfang, z1 am Ende, rise_dir in Blender-XY."""
        z1 = z0 if z1 is None else z1
        self.walk.append({'name': name, 'c': ((x0 + x1) / 2, (y0 + y1) / 2), 'h': ((x1 - x0) / 2, (y1 - y0) / 2),
                          'z0': z0, 'z1': z1, 'dir': rise_dir, 'empty': empty})

    def empty(self, name, loc, rot_z=0.0):
        self.empties[name] = (Vector(loc), rot_z)

    def lamp(self, x, y, zc, kind='panel'):
        name = self.uname('lamp')
        mb = K.MB()
        f_ceiling_lamp(mb, kind)
        o = KK.build(mb, name)
        o.location = (x, y, zc)
        self.objs.append(o)
        dz = 0.15 if kind == 'panel' else 1.45
        self.empty('light_%d' % (len(self.lights) + 1), (x, y, zc - dz))
        self.lights.append(name)

    # --- Wand-Attrappen innen (alle in self.trim, Weltkoordinaten)
    def _wall_frame(self, side, cav):
        x0, x1, y0, y1 = cav[:4]
        if side == 'front':
            return lambda u, off, z: (u, y1 - off, z), 'y'
        if side == 'back':
            return lambda u, off, z: (u, y0 + off, z), 'y'
        if side == 'left':
            return lambda u, off, z: (x0 + off, u, z), 'x'
        return lambda u, off, z: (x1 - off, u, z), 'x'

    def win(self, side, cav, u, z, w, h, frame='white', glass='glass', cross=False):
        P, ax = self._wall_frame(side, cav)

        def bx(u_, off, z_, su, sn, sz, role, d=0):
            c = P(u_, off, z_)
            s = (su, sn, sz) if ax == 'y' else (sn, su, sz)
            B(self.trim, c, s, role, d)
        bx(u, 0.012, z, w + 0.14, 0.03, h + 0.14, frame, 1)
        bx(u, 0.018, z, w, 0.03, h, glass, 1)
        if cross:
            bx(u, 0.035, z, 0.06, 0.02, h, frame, 1)

    def door_decal(self, side, cav, u, z0, w, h, role='white'):
        P, ax = self._wall_frame(side, cav)
        for off, su, sz, r, d in ((0.012, w + 0.16, h + 0.08, 'white', 1), (0.02, w, h, role, 0)):
            c = P(u, off, z0 + sz / 2)
            s = (su, 0.03, sz) if ax == 'y' else (0.03, su, sz)
            B(self.trim, c, s, r, d)
        c = P(u + w * 0.36, 0.05, z0 + h * 0.48)
        B(self.trim, c, (0.08, 0.04, 0.06) if ax == 'y' else (0.04, 0.08, 0.06), 'chrome')

    def wall_item(self, kind, fn, side, cav, u, z, **kw):
        """Wandobjekt (Rueckseite y=0 lokal) an eine Innenwand haengen."""
        x0, x1, y0, y1 = cav[:4]
        if side == 'front':
            loc, rot = (u, y1, z), math.pi
        elif side == 'back':
            loc, rot = (u, y0, z), 0.0
        elif side == 'left':
            loc, rot = (x0, u, z), -math.pi / 2
        else:
            loc, rot = (x1, u, z), math.pi / 2
        return self.add(kind, fn, loc[0], loc[1], loc[2], rot, col=False, **kw)


def shell_walls(room, body, cav, wall_top, doors, gates=(), z0=0.0):
    """Kollisionsquader der Aussenwaende (Tueren an der Front +Y). doors/gates: [(x0, x1)]."""
    bx0, bx1, by0, by1 = body
    cx0, cx1, cy0, cy1 = cav[:4]
    room.col('wall_back', bx0, bx1, by0, cy0, z0, wall_top)
    room.col('wall_left', bx0, cx0, cy0, cy1, z0, wall_top)
    room.col('wall_right', cx1, bx1, cy0, cy1, z0, wall_top)
    cuts = sorted([(a, b, 'door') for a, b in doors] + [(a, b, 'gate') for a, b in gates])
    x = bx0
    k = 0
    for a, b, kind in cuts:
        if a > x + 1e-3:
            k += 1
            room.col('wall_front_%d' % k, x, a, cy1, by1, z0, wall_top)
        if kind == 'gate':
            room.col('gate', a, b, cy1, by1, z0, wall_top)
        x = b
    if bx1 > x + 1e-3:
        k += 1
        room.col('wall_front_%d' % k, x, bx1, cy1, by1, z0, wall_top)


def partition(room, segs, z0, z1, name='iwall', role='white', door_tops=()):
    """Trennwand: segs [(x0, x1, y0, y1)] voll hoch, door_tops [(x0, x1, y0, y1, za)] Sturz ueber Durchgang."""
    mb = K.MB()
    for x0, x1, y0, y1 in segs:
        BX(mb, x0, x1, y0, y1, z0, z1, role)
        room.col('%s_%d' % (name, len([c for c in room.cols if c[0].startswith('col_' + name)]) + 1),
                 x0, x1, y0, y1, z0, z1)
    for x0, x1, y0, y1, za in door_tops:
        BX(mb, x0, x1, y0, y1, za, z1, role)
        BX(mb, x0 - 0.04, x1 + 0.04, y0 - 0.015, y1 + 0.015, za - 0.06, za, 'white', 2)
    o = KK.build(mb, room.uname('partition'))
    room.objs.append(o)


# ------------------------------------------------------------------ Gebaeude-Spezifikationen

def door_cut_fn(role='white'):
    def fn(n):
        if n.z < -0.5:
            return cell('concrete', 1)
        return cell(role, 1)
    return fn


def spec_admin():
    o = TK.build_admin()['obj']
    F, cav = 0.25, (-6.8, 6.8, -5.8, 2.8, 0.25, 3.5)
    far, st = hollow(o, [(cav, roles_fn(('concrete', 2), ('white', 3), ('white', 5)))],
                     [((-0.9, 0.9, 2.6, 3.56, F, 2.66), door_cut_fn())])
    R = Room(F)
    shell_walls(R, (-7.0, 7.0, -6.0, 3.0), cav, 7.3, [(-0.9, 0.9)])
    R.col('glass_front_1', -3.1, -0.9, 3.0, 3.3, 0.1, 7.3)
    R.col('glass_front_2', 0.9, 3.1, 3.0, 3.3, 0.1, 7.3)
    # Trennwaende: Grossraum vorne, Chefbuero hinten links, Archiv hinten rechts
    partition(R, [(-6.8, -2.7, -2.66, -2.54), (-1.6, 1.6, -2.66, -2.54), (2.7, 6.8, -2.66, -2.54),
                  (-0.06, 0.06, -5.8, -2.66)], F, 3.5,
              door_tops=[(-2.7, -1.6, -2.66, -2.54, F + 2.2), (1.6, 2.7, -2.66, -2.54, F + 2.2)])
    # Grossraum
    R.add('reception', f_counter, 0, 0.9, w=2.4, dep=0.6, h=1.05, body='accent')
    R.add('trophy', f_trophy, 0.75, 0.85, F + 1.05, col=False)
    R.add('register', f_register, -0.5, 0.82, F + 1.05, math.pi, col=False)
    for x, y in ((-4.8, 1.5), (-4.8, -1.0), (4.8, 1.5), (4.8, -1.0)):
        R.add('desk', f_desk, x, y)
        R.add('chair', f_chair, x, y + 0.6)
    R.add('water_cooler', f_cooler, -1.0, -2.25)
    R.add('flipchart', f_flipchart, 1.0, -2.05)
    for x in (-6.35, 6.35):
        R.add('plant', f_plant, x, 2.35)
    R.add('poster', f_frame, -4.5, -2.54, F + 1.75, 0.0, col=False, w=1.0, h=0.7, motif='arrow')
    # Chefbuero
    R.add('desk_boss', f_desk, -3.6, -4.35, rot=math.pi, w=2.0, dep=0.9, top='wood_dark', frame='wood_dark')
    R.add('chair_boss', f_chair, -3.6, -5.05, rot=math.pi, seat='dark')
    R.add('filing_cabinet', f_filing, -6.2, -5.45)
    for x in (-1.0, -1.6):
        R.add('filing_cabinet', f_filing, x, -5.45)
    R.add('frame_hq', f_frame, -3.6, -5.8, F + 1.9, 0.0, col=False, w=1.1, h=0.8, motif='hq')
    # Archiv
    for x in (1.0, 1.6, 2.2):
        R.add('filing_cabinet', f_filing, x, -5.45)
    R.add('shredder', f_shredder, 4.6, -5.5)
    R.add('archive_shelf', f_shelf, 6.55, -4.2, rot=math.pi / 2, w=2.0, dep=0.4, h=2.0, levels=3, goods='binders', seed=1)
    for x, y in ((-3.4, 0.2), (3.4, 0.2), (-3.6, -4.2), (3.6, -4.2)):
        R.lamp(x, y, 3.5)
    for x in (-5.6, -4.3, 4.3, 5.6):
        R.win('front', cav, x, 2.05, 1.0, 1.6)
    for x in (-2.0, 2.0):
        R.win('front', cav, x, 1.85, 1.9, 2.9, cross=True)
    for s in ('left', 'right'):
        for y in (-4.0, -1.5, 1.0):
            R.win(s, cav, y, 2.05, 1.4, 1.6)
    for x in (-4.5, -1.5, 1.5, 4.5):
        R.win('back', cav, x, 2.05, 1.4, 1.6)
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_step', -1.8, 1.8, 3.25, 4.0, 0.25)
    door = {'x0': -0.9, 'x1': 0.9, 'y': 3.0, 'sill': F, 'top': 2.66}
    return dict(id='town_admin_open', base='assets/models/town/town_admin.glb', big=True, shell=o, far=far,
                stats=st, room=R, cav=cav, door=door, view=((0, 0, 3.5), 24), base_budget=2500)


def spec_canteen():
    o = TK.build_canteen()['obj']
    F, cav = 0.25, (-5.8, 5.8, -6.3, 1.3, 0.25, 3.6)
    far, st = hollow(o, [(cav, roles_fn(('wood_light', 2), ('cream', 4), ('white', 5)))],
                     [((-0.9, 0.9, 1.1, 1.75, F, 2.66), door_cut_fn())])
    R = Room(F)
    shell_walls(R, (-6.0, 6.0, -6.5, 1.5), cav, 3.9, [(-0.9, 0.9)])
    R.add('counter', f_counter, 0, -4.6, w=6.0, dep=0.7, h=1.05, body='accent2', top='chrome')
    R.add('kitchen_line', f_kitchen_line, 0, -5.98, w=5.0)
    R.add('coffee_machine', f_coffee_machine, -2.0, -4.62, F + 1.05, col=False)
    R.add('tray_stack', f_tray_stack, 2.4, -4.55, F + 1.05, col=False)
    R.add('trophy', f_trophy, 0.8, -4.65, F + 1.05, col=False)
    for x in (-3.4, 3.4):
        for y in (-2.2, 0.0):
            R.add('table', f_table, x, y)
            R.add('bench', f_bench, x, y - 0.62)
            R.add('bench', f_bench, x, y + 0.62)
    for x in (-5.35, 5.35):
        R.add('plant', f_plant, x, 0.85)
    R.add('suggestion_box', f_suggestion_box, -1.7, 1.3, F + 1.5, math.pi, col=False)
    R.add('clock', f_clock, 3.0, -6.3, F + 2.65, 0.0, col=False)
    R.add('chalkboard', f_chalkboard, -3.6, -6.3, F + 2.3, 0.0, col=False)
    for x, y in ((-3.4, -1.1), (3.4, -1.1), (0, -1.1), (-2.0, -4.6), (2.0, -4.6)):
        R.lamp(x, y, 3.6)
    for x in (-4.4, -2.3, 2.3, 4.4):
        R.win('front', cav, x, 1.85, 1.7, 2.0)
    for s in ('left', 'right'):
        for y in (-4.5, -1.5):
            R.win(s, cav, y, 2.1, 1.6, 1.3, cross=True)
    R.door_decal('back', cav, 3.5, F, 1.0, 2.05, 'metal')
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_terrace', -6.6, 6.6, 1.5, 7.2, 0.25)
    door = {'x0': -0.9, 'x1': 0.9, 'y': 1.5, 'sill': F, 'top': 2.66}
    return dict(id='town_canteen_open', base='assets/models/town/town_canteen.glb', big=True, shell=o, far=far,
                stats=st, room=R, cav=cav, door=door, view=((0, 0.5, 2.2), 25), base_budget=2500)


def spec_gas_station():
    o = TK.build_gas_station()['obj']
    F, cav = 0.22, (-4.0, 4.0, -7.2, -3.4, 0.22, 3.42)
    far, st = hollow(o, [(cav, roles_fn(('white', 2), ('white', 4), ('white', 5)))],
                     [((-0.8, 0.8, -3.6, -2.95, F, 2.63), door_cut_fn())])
    R = Room(F)
    shell_walls(R, (-4.2, 4.2, -7.4, -3.2), cav, 3.62, [(-0.8, 0.8)])
    R.add('cash_counter', f_counter, 2.6, -4.6, w=2.2, dep=0.6, h=1.0, body='accent2')
    R.add('register', f_register, 2.2, -4.7, F + 1.0, math.pi, col=False)
    R.add('trophy', f_trophy, 3.4, -4.7, F + 1.0, col=False)
    R.add('coffee_machine', f_coffee_machine, 1.85, -4.55, F + 1.0, col=False)
    R.add('back_shelf', f_shelf, 2.6, -6.98, w=2.2, dep=0.4, h=2.0, goods='cigs', seed=3)
    for y in (-6.4, -5.55):
        R.add('fridge', f_fridge, -3.62, y, rot=-math.pi / 2)
    for y in (-4.6, -6.0):
        R.add('gondola', f_gondola, -1.4, y)
    R.add('can_display', f_can_display, 0.6, -6.85)
    R.add('calendar', f_calendar, -1.2, -7.2, F + 1.9, 0.0, col=False)
    for x, y in ((-1.5, -5.3), (2.0, -5.3)):
        R.lamp(x, y, 3.42)
    R.win('front', cav, -2.075, 1.77, 2.45, 2.3, cross=True)
    R.win('front', cav, 2.075, 1.77, 2.45, 2.3, cross=True)
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_sidewalk', -9.0, 9.0, -8.0, -2.2, 0.22)
    door = {'x0': -0.8, 'x1': 0.8, 'y': -3.2, 'sill': F, 'top': 2.63}
    return dict(id='town_gas_station_open', base='assets/models/town/town_gas_station.glb', big=True, shell=o,
                far=far, stats=st, room=R, cav=cav, door=door, view=((0, -2.5, 2.2), 21), base_budget=2500)


def spec_trader():
    o = TK.build_trader()['obj']
    F, cav = 1.3, (-6.8, 6.8, -7.8, 1.3, 1.3, 5.9)
    far, st = hollow(o, [(cav, roles_fn(('concrete', 3), ('wood_light', 2), ('wood_light', 4)))],
                     [((-2.5, 2.5, 1.1, 1.8, F, 5.3), door_cut_fn('navy'))])
    R = Room(F)
    shell_walls(R, (-7.0, 7.0, -8.0, 1.5), cav, 6.1, [(-2.5, 2.5)])
    for y in (-5.6, -2.5):
        R.add('lumber_rack', f_lumber_rack, -6.25, y, rot=-math.pi / 2)
    R.add('lumber_rack', f_lumber_rack, -1.0, -7.25, w=4.0)
    R.add('sales_counter', f_counter, 4.6, -0.6, rot=math.pi / 2, w=2.4, dep=0.6, h=1.05, body='wood')
    R.add('register', f_register, 4.55, -0.2, F + 1.05, -math.pi / 2, col=False)
    R.add('scale', f_scale, 4.6, -1.3, F + 1.05, math.pi / 2, col=False)
    R.add('trophy', f_trophy, 4.6, 0.35, F + 1.05, math.pi / 2, col=False)
    R.add('chair', f_chair, 5.4, -0.6, rot=-math.pi / 2)
    R.add('flipchart', f_flipchart, 6.2, -4.2, rot=math.pi / 2)
    R.add('pallet_boards', f_pallet_boards, 1.6, -3.6)
    R.add('pallet_boards', f_pallet_boards, 3.0, -3.6, layers=6)
    R.add('pallet_jack', f_jack, 2.2, -1.6, rot=0.4)
    R.add('filing_cabinet', f_filing, 6.45, -2.6, rot=math.pi / 2)
    for x, y in ((-3.0, -3.0), (3.0, -3.0), (0.0, -0.6)):
        R.lamp(x, y, 5.9, kind='hall')
    for s in ('left', 'right'):
        for y in (-5.9, -3.1, -0.3):
            R.win(s, cav, y, 4.7, 1.8, 0.8)
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_dock', -5.0, 5.0, 1.5, 4.0, 1.3)
    for i, z in enumerate((1.0, 0.7, 0.4)):
        R.walk_rect('walk_step_%d' % (i + 1), 5.35 + i * 0.35, 5.7 + i * 0.35, 1.6, 4.0, z)
    R.walk_rect('walk_ramp', -9.0, -5.0, 1.6, 4.0, 0.1, 1.3, rise_dir=(1, 0))
    door = {'x0': -2.5, 'x1': 2.5, 'y': 1.5, 'sill': F, 'top': 5.3}
    return dict(id='town_trader_open', base='assets/models/town/town_trader.glb', big=True, shell=o, far=far,
                stats=st, room=R, cav=cav, door=door, view=((0, -1, 3.2), 27), base_budget=2500)


def spec_worker_house(v):
    o = TK.build_worker_house(v)['obj']
    F, cav = 0.55, (-3.26, 3.26, -5.3, 2.3, 0.55, 3.3)
    far, st = hollow(o, [(cav, roles_fn(('wood', 2), ('cream', 4) if v == 'a' else ('white', 3), ('white', 5)))],
                     [((-2.25, -1.15, 2.1, 2.75, F, 2.77), door_cut_fn())])
    R = Room(F)
    shell_walls(R, (-3.46, 3.46, -5.5, 2.5), cav, 6.35, [(-2.25, -1.15)])
    partition(R, [(-3.26, -0.55, -1.66, -1.54), (0.55, 3.26, -1.66, -1.54)], F, 3.3,
              door_tops=[(-0.55, 0.55, -1.66, -1.54, F + 2.2)])
    R.add('kitchen_line', f_kitchen_line, 2.95, 0.2, rot=math.pi / 2, w=2.4)
    R.add('table', f_table, 1.0, 0.5, w=1.2, dep=0.8)
    R.add('bench', f_bench, 1.0, -0.12, w=1.2)
    R.add('bench', f_bench, 1.0, 1.12, w=1.2)
    R.add('sofa', f_sofa, -2.83, -0.65, rot=-math.pi / 2, w=1.6)
    R.add('tv', f_tv, -1.2, -0.85, rot=math.pi / 2, w=0.9)
    R.add('trophy', f_trophy, -1.2, -1.32, F + 0.44, math.pi / 2, col=False, s=0.8)
    R.add('frame_hq', f_frame, -3.26, -0.65, F + 1.6, -math.pi / 2, col=False, motif='hq')
    R.add('calendar', f_calendar, 1.0, -1.54, F + 1.5, math.pi, col=False)
    R.add('coat_rack', f_coat_rack, -2.95, 1.95)
    for s in (-1, 1):
        R.add('bunk_bed', f_bunk, s * 2.75, -3.7, rot=-s * math.pi / 2)
        R.add('locker', f_locker, s * 2.98, -2.0, rot=s * math.pi / 2)
    for x, y in ((0.0, 0.4), (0.0, -3.5)):
        R.lamp(x, y, 3.3)
    R.win('front', cav, 1.3, F + 1.4, 1.8, 1.4, cross=True)
    for x in (-1.5, 1.5):
        R.win('back', cav, x, F + 1.4, 1.1, 1.2, cross=True)
    R.door_decal('back', cav, 0.0, F, 0.9, 2.05, 'white')
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_step_1', -2.4, -1.0, 2.5, 3.0, 0.4)
    R.walk_rect('walk_step_2', -2.4, -1.0, 3.0, 3.4, 0.25)
    door = {'x0': -2.25, 'x1': -1.15, 'y': 2.5, 'sill': F, 'top': 2.77}
    return dict(id='town_worker_house_%s_open' % v, base='assets/models/town/town_worker_house_%s.glb' % v,
                big=True, shell=o, far=far, stats=st, room=R, cav=cav, door=door, view=((0, -1, 3.2), 15.5),
                base_budget=2500)


def spec_water_tower():
    o = TK.build_water_tower()['obj']
    F, cav = 0.1, (-1.0, 1.0, -0.8, 0.8, 0.1, 2.35)
    far, st = hollow(o, [(cav, roles_fn(('concrete', 3), ('cream', 4), ('white', 5)))],
                     [((-0.57, 0.57, 0.6, 1.25, F, 2.32), door_cut_fn())],
                     protect=lambda lo, hi: hi[2] - lo[2] > 5.0 and abs(lo[0] + hi[0]) < 0.1)
    R = Room(F)
    shell_walls(R, (-1.2, 1.2, -1.0, 1.0), cav, 2.5, [(-0.57, 0.57)])
    R.col('riser_pipe', -0.45, 0.45, -0.45, 0.45, 0.0, 2.7)
    R.add('pump', f_pump, -0.74, -0.15, rot=-math.pi / 2)
    R.add('valve', f_valve, 0.0, 0.47, F + 1.15, col=False)
    R.wall_item('control_panel', f_control_panel, 'right', cav, -0.35, F + 1.35)
    R.add('stool', f_stool, 0.72, 0.5)
    R.add('calendar', f_calendar, -0.62, -0.8, F + 1.5, 0.0, col=False)
    R.lamp(0.65, -0.45, 2.35)
    R.walk_rect('walk_floor', *cav[:4], F)
    door = {'x0': -0.57, 'x1': 0.57, 'y': 1.0, 'sill': F, 'top': 2.32}
    return dict(id='town_water_tower_open', base='assets/models/town/town_water_tower.glb', big=True, shell=o,
                far=far, stats=st, room=R, cav=cav, door=door, view=((0, 0, 4.0), 17.0), base_budget=2500,
                cut_z=2.0, cut_view=((0, 0, 1.0), 6.0))


# ---- Basislager (kleine 64x64-Palette)

def build_site_office_open():
    """Baucontainer wie buildings.build_site_office, aber High-Cube (2,9 m) und breitere Tuer."""
    C = KK.C
    box, cyl = KK.box, KK.cyl
    mb = K.MB()
    HX, HY, H = 3.0, 1.25, 2.9
    box(mb, (0, 0, H / 2), (5.86, 2.36, H - 0.14), 'ochre', bevel=0.04)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 2.92, sy * 1.17, H / 2), (0.16, 0.16, H - 0.16), 'grey', 2, bevel=0)
            for z in (0.09, H - 0.09):
                box(mb, (sx * (HX - 0.09), sy * (HY - 0.09), z), (0.18, 0.18, 0.18), 'grey', 1, bevel=0)
    for z in (0.1, H - 0.1):
        for sy in (-1, 1):
            box(mb, (0, sy * 1.17, z), (5.66, 0.14, 0.16), 'grey', 2, bevel=0)
        for sx in (-1, 1):
            box(mb, (sx * 2.92, 0, z), (0.14, 2.16, 0.16), 'grey', 2, bevel=0)
    for i in range(11):
        x = -2.5 + 0.5 * i
        if 0.4 < x < 1.6:
            continue
        box(mb, (x, -1.2, H / 2), (0.18, 0.06, H - 0.4), 'ochre', 2, bevel=0)
    for sx in (-1, 1):
        for y in (-0.6, 0.0, 0.6):
            box(mb, (sx * 2.95, y, H / 2), (0.06, 0.18, H - 0.4), 'ochre', 2, bevel=0)
    for x in (-2.75, -1.0, 0.9, 2.7):
        box(mb, (x, 1.2, H / 2), (0.18, 0.06, H - 0.4), 'ochre', 2, bevel=0)
    # Tuerzarge um die Oeffnung (x -2.45 .. -1.35, z 0.34 .. 2.56)
    for x in (-2.5, -1.3):
        box(mb, (x, 1.2, 1.47), (0.1, 0.08, 2.26), 'cream', bevel=0)
    box(mb, (-1.9, 1.2, 2.6), (1.3, 0.08, 0.1), 'cream', bevel=0)
    for x, y, s in ((0.0, 1.2, 1), (1.8, 1.2, 1), (1.0, -1.2, -1)):
        box(mb, (x, y, 1.7), (1.3 if s > 0 else 1.0, 0.06, 1.0), 'cream', bevel=0)
        box(mb, (x, y + s * 0.02, 1.7), (1.1 if s > 0 else 0.8, 0.06, 0.8), 'glass', bevel=0)
        box(mb, (x, y + s * 0.06, 1.17), (1.4 if s > 0 else 1.1, 0.14, 0.06), 'navy', bevel=0)
    box(mb, (-1.5, -1.45, 2.1), (0.8, 0.45, 0.6), 'grey', 4, bevel=0.2)
    box(mb, (-1.5, -1.68, 2.1), (0.55, 0.04, 0.4), 'navy', bevel=0)
    # Podest auf Bodenhoehe 0,34 + Stufe, Handlauf
    box(mb, (-1.9, 1.7, 0.17), (1.4, 0.9, 0.34), 'grey', 2, bevel=0.1)
    box(mb, (-1.9, 2.35, 0.09), (1.4, 0.45, 0.18), 'grey', 2, bevel=0.1)
    cyl(mb, (-2.65, 2.5, 0.18), (-2.65, 2.5, 1.2), 0.035, 5, 'steel', cap=False)
    cyl(mb, (-2.65, 1.3, 0.34), (-2.65, 1.3, 1.34), 0.035, 5, 'steel', cap=False)
    cyl(mb, (-2.65, 2.55, 1.2), (-2.65, 1.28, 1.36), 0.04, 5, 'steel')
    cyl(mb, (1.9, -0.6, H), (1.9, -0.6, H + 0.45), 0.04, 5, 'grey', cap=False)
    d = Vector((0, 0.55, 0.83)).normalized()
    c = Vector((1.9, -0.6, H + 0.5))
    K.add_tube(mb, [c - d * 0.05, c + d * 0.16], [0.06, 0.45], 10, lambda k, i: C('cream', 2),
               cap_cell=C('cream', 4), cap_start_cell=C('cream', 2))
    cyl(mb, c + d * 0.16, c + d * 0.55, 0.02, 4, 'grey', cap=False)
    box(mb, c + d * 0.57, (0.08, 0.08, 0.08), 'navy', bevel=0)
    fx, fy = 3.6, 0.9
    box(mb, (fx, fy, 0.1), (0.4, 0.4, 0.2), 'grey', 2, bevel=0.2)
    cyl(mb, (fx, fy, 0.2), (fx, fy, 6.0), 0.05, 6, 'steel')
    K.add_shape(mb, K.ico(0), (fx, fy, 6.07), (0.09,) * 3, None, lambda n: C('yellow'), smooth=False)
    box(mb, (fx + 0.37, fy + 0.056, 5.45), (0.75, 0.03, 0.9), 'coral', bevel=0.2, rot=0.15)
    box(mb, (fx + 1.11, fy + 0.057, 5.45), (0.75, 0.03, 0.9), 'coral', 2, bevel=0.2, rot=-0.15)
    return KK.build(mb, 'site_office_open_shell')


def spec_site_office():
    o = build_site_office_open()
    F, cav = 0.34, (-2.73, 2.73, -0.98, 0.98, 0.34, 2.7)
    far, st = hollow(o, [(cav, roles_fn(('wood', 2), ('cream', 5), ('cream', 6)))],
                     [((-2.45, -1.35, 0.8, 1.45, F, 2.56), door_cut_fn('cream'))])
    R = Room(F)
    shell_walls(R, (-2.93, 2.93, -1.18, 1.18), cav, 2.9, [(-2.45, -1.35)])
    R.add('desk', f_desk, 1.6, -0.62, w=1.4, dep=0.7)
    R.add('chair', f_chair, 1.6, 0.0)
    R.add('trophy', f_trophy, 2.1, -0.55, F + 0.74, col=False)
    R.add('filing_cabinet', f_filing, 2.42, 0.62, rot=math.pi / 2, drawers=3, h=1.0)
    R.add('water_cooler', f_cooler, -2.5, -0.74)
    R.add('flipchart', f_flipchart, -0.45, -0.6)
    R.add('coat_rack', f_coat_rack, -0.9, 0.72)
    R.add('calendar', f_calendar, 0.6, -0.98, F + 1.5, 0.0, col=False)
    for x in (-1.2, 1.4):
        R.lamp(x, 0, 2.7)
    R.win('front', cav, 0.0, 1.7, 1.1, 0.8)
    R.win('front', cav, 1.8, 1.7, 1.1, 0.8)
    R.win('back', cav, 1.0, 1.7, 0.8, 0.8)
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_landing', -2.6, -1.2, 1.25, 2.15, 0.34)
    R.walk_rect('walk_step', -2.6, -1.2, 2.15, 2.58, 0.18)
    door = {'x0': -2.45, 'x1': -1.35, 'y': 1.18, 'sill': F, 'top': 2.56}
    return dict(id='site_office_open', base='assets/models/buildings/site_office.glb', big=False, shell=o, far=far,
                stats=st, room=R, cav=cav, door=door, view=((0.4, 0, 2.0), 10.0), base_budget=1500, cut_z=2.2)


def spec_garage():
    info = BLD.build_garage_hangar()
    body, door_obj, arm = info['parts'][0], info['parts'][1], info['arm']
    F, cav = 0.1, (-9.8, 9.8, -7.3, 7.3, 0.1, 5.8)
    far, st = hollow(body, [(cav, roles_fn(('grey', 3), ('cream', 4), ('cream', 5)))],
                     [((7.95, 9.05, 6.9, 7.8, F, 2.32), door_cut_fn('navy'))])
    R = Room(F)
    shell_walls(R, (-10.0, 10.0, -7.5, 7.5), cav, 6.0, [(7.95, 9.05)], gates=[(-7.0, 7.0)])
    for x in (-5.0, -2.3):
        R.add('workbench', f_workbench, x, -6.88)
    R.add('trophy', f_trophy, -5.7, -6.8, F + 0.9, col=False)
    for x, y in ((-9.25, -6.75), (-9.25, -5.95), (-8.45, -6.75), (-9.25, -5.15)):
        R.add('tire_stack', f_tire_stack, x, y, n=3 + int(abs(x * 10 + y)) % 3)
    for i, (x, y) in enumerate(((9.3, -6.8), (8.65, -6.8), (9.3, -6.15), (8.65, -6.15), (8.0, -6.8))):
        R.add('oil_barrel', f_barrel, x, y, role='barrel' if i % 2 == 0 else 'barrel2')
    R.add('oil_puddle', f_puddle, 7.6, -5.9, col=False)
    R.add('shelf', f_shelf, 9.55, -2.4, rot=math.pi / 2, w=2.4, dep=0.5, h=2.2, goods='parts', seed=4)
    R.add('compressor', f_compressor, 1.0, -6.85)
    R.add('calendar', f_calendar, -0.6, -7.3, F + 1.6, 0.0, col=False)
    R.add('chalkboard', f_chalkboard, -9.8, -2.0, F + 1.6, -math.pi / 2, col=False)
    for x in (-5.0, 0.0, 5.0):
        for y in (-3.5, 3.0):
            R.lamp(x, y, 5.9, kind='hall')
    for s in ('left', 'right'):
        for y in (-4.5, 0.0, 4.5):
            R.win(s, cav, y, 4.3, 2.7, 0.85)
    R.walk_rect('walk_floor', *cav[:4], F)
    door = {'x0': 7.95, 'x1': 9.05, 'y': 7.5, 'sill': F, 'top': 2.32}
    gate = {'x0': -7.0, 'x1': 7.0, 'y': 7.4, 'sill': F, 'top': 5.0, 'object': 'door', 'action': 'DoorOpen'}
    return dict(id='garage_hangar_open', base='assets/models/buildings/garage_hangar.glb', big=False, shell=body,
                far=far, stats=st, room=R, cav=cav, door=door, gate=gate, arm=arm, extra=[door_obj],
                view=((0, 0, 3.0), 28), base_budget=2500, cut_z=3.4)


def kiosk_mb(mb, x0, x1, y0, y1, zf, H, door_x, door_w=1.1, wall='cream', trim='turq', roof='coral'):
    """Kleines Kassenhaus (Basislager-Tankstelle): Platte, Korpus, Sockel, Flachdach mit Vordach,
    Tuerzarge, Fenster. Front +Y."""
    C = KK.C
    box = KK.box
    TKb = TK.bx
    TKb(mb, x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.3, 0, zf, 'grey', 2)
    TKb(mb, x0, x1, y0, y1, zf, zf + H, wall, 4)
    TKb(mb, x0 - 0.02, x1 + 0.02, y0 - 0.02, y1 + 0.02, zf, zf + 0.4, trim, 2)
    TKb(mb, x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.65, zf + H, zf + H + 0.18, roof, 2)
    TKb(mb, x0 - 0.22, x1 + 0.22, y1 + 0.63, y1 + 0.67, zf + H - 0.05, zf + H + 0.2, 'navy', 3)
    for x in (door_x - door_w / 2 - 0.06, door_x + door_w / 2 + 0.06):
        TKb(mb, x - 0.06, x + 0.06, y1 - 0.02, y1 + 0.06, zf, zf + 2.3, 'navy', 3)
    TKb(mb, door_x - door_w / 2 - 0.12, door_x + door_w / 2 + 0.12, y1 - 0.02, y1 + 0.06, zf + 2.22, zf + 2.34,
        'navy', 3)
    wx = (x0 + door_x - door_w / 2) / 2
    TKb(mb, wx - 0.55, wx + 0.55, y1, y1 + 0.05, zf + 1.0, zf + 2.0, 'cream', 6)
    TKb(mb, wx - 0.45, wx + 0.45, y1 + 0.02, y1 + 0.08, zf + 1.1, zf + 1.9, 'glass', 3)
    TKb(mb, wx - 0.6, wx + 0.6, y1, y1 + 0.16, zf + 0.94, zf + 1.0, 'navy', 3)
    TKb(mb, x0 - 0.05, x0, -0.5, 0.5, zf + 1.2, zf + 2.0, 'cream', 6)
    TKb(mb, x0 - 0.08, x0, -0.42, 0.42, zf + 1.28, zf + 1.92, 'glass', 3)
    return mb


def spec_fuel_station():
    info = BLD.build_fuel_station()
    body, root = info['parts'][0], info['root']
    bpy.data.objects.remove(root, do_unlink=True)
    F = 0.15
    mb = K.MB()
    kiosk_mb(mb, -5.4, -2.4, -1.3, 1.3, F, 2.8, -3.2)
    kiosk = KK.build(mb, 'kiosk')
    cav = (-5.2, -2.6, -1.1, 1.1, F, F + 2.6)
    far_k, st = hollow(kiosk, [(cav, roles_fn(('grey', 4), ('cream', 5), ('cream', 6)))],
                       [((-3.75, -2.65, 0.9, 1.5, F, F + 2.22), door_cut_fn('navy'))])
    # Tank/Zapfsaeule und Kassenhaus zu einer Huelle verbinden
    body_far = body.copy()
    body_far.data = body.data.copy()
    link(body_far)
    shell = join([body, kiosk], 'fuel_station_open_shell')
    fo = bpy.data.objects.new('_kf', far_k)
    link(fo)
    far_o = join([body_far, fo], '_far2')
    far = far_o.data
    bpy.data.objects.remove(far_o, do_unlink=True)
    R = Room(F)
    shell_walls(R, (-5.4, -2.4, -1.3, 1.3), cav, F + 2.8, [(-3.75, -2.65)])
    R.add('cash_counter', f_counter, -4.4, 0.1, rot=-math.pi / 2, w=1.4, dep=0.5, h=1.0, body='accent')
    R.add('register', f_register, -4.42, 0.35, F + 1.0, math.pi / 2, col=False)
    R.add('trophy', f_trophy, -4.42, -0.35, F + 1.0, math.pi / 2, col=False, s=0.8)
    R.add('stool', f_stool, -4.95, 0.1)
    R.add('shelf', f_shelf, -3.9, -0.9, w=1.1, dep=0.35, h=1.8, goods='mixed', seed=5)
    R.add('fridge', f_fridge, -2.95, -0.75, rot=math.pi / 2, w=0.6, dep=0.6, h=1.8)
    R.add('calendar', f_calendar, -5.2, 0.85, F + 1.5, -math.pi / 2, col=False)
    R.lamp(-3.9, 0.0, F + 2.6)
    R.win('front', cav, -4.575, F + 1.5, 0.9, 0.8)
    R.win('left', cav, 0.0, F + 1.6, 0.84, 0.64)
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_apron', -5.6, -2.2, 1.3, 1.6, F)
    door = {'x0': -3.75, 'x1': -2.65, 'y': 1.3, 'sill': F, 'top': F + 2.22}
    return dict(id='fuel_station_open', base='assets/models/buildings/fuel_station.glb', big=False, shell=shell,
                far=far, stats=st, room=R, cav=cav, door=door, view=((-1.6, 0, 1.6), 10.5), base_budget=1000,
                cut_z=F + 2.0, cut_view=((-3.6, 0.2, 1.0), 7.0), note='Kassenhaus (3,0 x 2,6 m) links neben Tank und Zapfsaeule ergaenzt; '
                                    'das Ausgangsmodell hatte keinen Innenraum.')


def hut_mb(mb, x0, x1, y0, y1, zf, H, door_x, door_w=1.1):
    """Platzwart-Huette (Holzlager): Holzschwelle, Bretterwand mit Leisten, Satteldach, Ofenrohr."""
    TKb = TK.bx
    TKb(mb, x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.2, 0, zf, 'wood', 1)
    TKb(mb, x0, x1, y0, y1, zf, zf + H, 'wood', 4)
    n = int((x1 - x0) / 0.5)
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        if abs(x - door_x) < door_w / 2 + 0.12:
            continue
        TKb(mb, x - 0.04, x + 0.04, y1, y1 + 0.04, zf, zf + H, 'wood', 2)
        TKb(mb, x - 0.04, x + 0.04, y0 - 0.04, y0, zf, zf + H, 'wood', 2)
    for x in (x0, x1):
        for y in (y0, y1):
            TKb(mb, x - 0.1, x + 0.1, y - 0.1, y + 0.1, zf, zf + H, 'wood', 1)
    TK.prism(mb, [(x0, y0, zf + H), (x0, y1, zf + H), (x0, (y0 + y1) / 2, zf + H + 0.9)], (x1 - x0, 0, 0), 'wood', 3)
    TK.gable_roof(mb, x0, x1, y0, y1, zf + H, 0.9, 0.3, 0.14, 'coral', 2, ridge='x', side_ov=0.3)
    for x in (door_x - door_w / 2 - 0.07, door_x + door_w / 2 + 0.07):
        TKb(mb, x - 0.07, x + 0.07, y1 - 0.02, y1 + 0.07, zf, zf + 2.3, 'navy', 3)
    TKb(mb, door_x - door_w / 2 - 0.14, door_x + door_w / 2 + 0.14, y1 - 0.02, y1 + 0.07, zf + 2.2, zf + 2.36,
        'navy', 3)
    wx = x0 + 1.0
    TKb(mb, wx - 0.5, wx + 0.5, y1, y1 + 0.06, zf + 1.1, zf + 2.0, 'cream', 5)
    TKb(mb, wx - 0.4, wx + 0.4, y1 + 0.02, y1 + 0.09, zf + 1.2, zf + 1.9, 'glass', 3)
    TKb(mb, x0 - 0.06, x0, 3.0, 3.9, zf + 1.2, zf + 2.0, 'cream', 5)
    TKb(mb, x0 - 0.09, x0, 3.08, 3.82, zf + 1.28, zf + 1.92, 'glass', 3)
    # Stufen vor der Tuer
    TKb(mb, door_x - 0.75, door_x + 0.75, y1 + 0.2, y1 + 0.5, 0, 0.2, 'wood', 2)
    TKb(mb, door_x - 0.75, door_x + 0.75, y1 + 0.5, y1 + 0.8, 0, 0.1, 'wood', 2)
    # Ofenrohr ueber Dach
    KK.cyl(mb, (x0 + 3.4, y0 + 0.6, zf + H + 0.2), (x0 + 3.4, y0 + 0.6, zf + H + 1.2), 0.08, 6, 'tire', cap=False)
    KK.cyl(mb, (x0 + 3.4, y0 + 0.6, zf + H + 1.2), (x0 + 3.4, y0 + 0.6, zf + H + 1.3), 0.14, 6, 'tire')
    return mb


def spec_log_yard():
    info = BLD.build_log_yard()
    parts, root = info['parts'], info['root']
    bpy.data.objects.remove(root, do_unlink=True)
    body = parts[0]
    piles = parts[1:]
    F = 0.3
    hx0, hx1, hy0, hy1 = -10.6, -6.6, 2.7, 5.7
    mb = K.MB()
    hut_mb(mb, hx0, hx1, hy0, hy1, F, 2.6, -7.6)
    hut = KK.build(mb, 'hut')
    cav = (-10.4, -6.8, 2.9, 5.5, F, 2.7)
    far_h, st = hollow(hut, [(cav, roles_fn(('wood', 2), ('wood', 5), ('wood', 6)))],
                       [((-8.15, -7.05, 5.3, 5.9, F, F + 2.22), door_cut_fn('navy'))])
    body_far = body.copy()
    body_far.data = body.data.copy()
    link(body_far)
    shell = join([body, hut], 'log_yard_open_shell')
    fo = bpy.data.objects.new('_hf', far_h)
    link(fo)
    far_o = join([body_far, fo], '_far2')
    far = far_o.data
    bpy.data.objects.remove(far_o, do_unlink=True)
    R = Room(F)
    shell_walls(R, (hx0, hx1, hy0, hy1), cav, F + 2.6, [(-8.15, -7.05)])
    R.add('desk', f_desk, -9.55, 3.27, w=1.2, dep=0.7)
    R.add('chair', f_chair, -9.55, 3.9)
    R.add('trophy', f_trophy, -9.0, 3.25, F + 0.74, col=False, s=0.8)
    R.add('stove', f_stove, -7.25, 3.3)
    R.add('shelf', f_shelf, -10.18, 4.85, rot=-math.pi / 2, w=1.1, dep=0.35, h=1.8, goods='binders', seed=6)
    R.add('side_table', f_table, -8.55, 3.15, w=0.6, dep=0.5, h=0.8)
    R.add('coffee_machine', f_coffee_machine, -8.55, 3.15, F + 0.8, col=False)
    R.add('calendar', f_calendar, -8.4, 2.9, F + 1.6, 0.0, col=False)
    R.add('clock', f_clock, -6.8, 4.4, F + 2.1, math.pi / 2, col=False)
    R.lamp(-8.6, 4.2, 2.7)
    R.win('front', cav, -9.6, F + 1.55, 0.8, 0.7)
    R.win('left', cav, 3.45, F + 1.6, 0.74, 0.64)
    R.walk_rect('walk_floor', *cav[:4], F)
    R.walk_rect('walk_step_1', -8.35, -6.85, 5.9, 6.2, 0.2)
    R.walk_rect('walk_step_2', -8.35, -6.85, 6.2, 6.5, 0.1)
    door = {'x0': -8.15, 'x1': -7.05, 'y': 5.7, 'sill': F, 'top': F + 2.22}
    return dict(id='log_yard_open', base='assets/models/buildings/log_yard.glb', big=False, shell=shell, far=far,
                stats=st, room=R, cav=cav, door=door, extra=piles, view=((0, 0, 0.8), 30),
                cut_view=((-8.6, 4.2, 1.2), 7.5), base_budget=3000, cut_z=F + 2.0,
                note='Platzwart-Huette (4 x 3 m) im Holzlager ergaenzt; das Ausgangsmodell hatte keine Huette. '
                     'Stapel pile_1..3 wie im Original.')


# ---- Wachturm mit Treppenturm

STAIR = {'lanes': ((-1.0, -0.05), (0.05, 1.0)), 'y_near': (2.2, 3.2), 'y_far': (5.8, 6.8), 'flights': 4,
         'risers': 11, 'tread': 0.26}


def build_watchtower_climb(R):
    """Wachturm wie buildings.build_watchtower, ohne angelehnte Leiter; davor ein Treppenturm mit vier
    Laeufen a 11 Steigungen (0,21 m), Podesten und Steg zur Plattform (Oeffnung vorne in der Bruestung)."""
    C = KK.C
    box = KK.box
    beam = BLD.beam
    mb = K.MB()
    PZ = 9.0
    b, t = 2.0, 1.35
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * b, sy * b, 0.15), (0.5, 0.5, 0.3), 'grey', 3, bevel=0.2)
            beam(mb, (sx * b, sy * b, 0.0), (sx * t, sy * t, PZ), 0.26, 0.26, 'wood', 2)

    def at(z):
        return b + (t - b) * z / PZ
    for z in (4.5, PZ - 0.2):
        h = at(z)
        for s in (-1, 1):
            box(mb, (0, s * h, z), (2 * h + 0.2, 0.14, 0.18), 'wood', 3, bevel=0)
            box(mb, (s * h, 0, z), (0.14, 2 * h + 0.2, 0.18), 'wood', 3, bevel=0)
    for z0, z1 in ((0.4, 4.5), (4.5, PZ - 0.2)):
        h0, h1 = at(z0), at(z1)
        for s in (-1, 1):
            for d in (-1, 1):
                beam(mb, (-d * h0, s * (h0 + 0.03), z0), (d * h1, s * (h1 + 0.03), z1), 0.1, 0.1, 'wood', 4,
                     x_hint=(0, 1, 0))
                beam(mb, (s * (h0 + 0.03), -d * h0, z0), (s * (h1 + 0.03), d * h1, z1), 0.1, 0.1, 'wood', 4,
                     x_hint=(1, 0, 0))
    box(mb, (0, 0, PZ + 0.13), (3.5, 3.5, 0.26), 'wood', 4, bevel=0.2)
    DZ = PZ + 0.26
    rh = 1.0
    box(mb, (0, -1.68, DZ + rh / 2), (3.4, 0.1, rh), 'wood', 3, bevel=0.15)
    box(mb, (0, -1.68, DZ + rh + 0.04), (3.56, 0.18, 0.08), 'wood', 1, bevel=0)
    for s in (-1, 1):
        box(mb, (s * 1.68, 0, DZ + rh / 2), (0.1, 3.4, rh), 'wood', 3, bevel=0.15)
        box(mb, (s * 1.08, 1.68, DZ + rh / 2), (1.24, 0.1, rh), 'wood', 3, bevel=0.15)
        box(mb, (s * 1.68, 0, DZ + rh + 0.04), (0.18, 3.56, 0.08), 'wood', 1, bevel=0)
        box(mb, (s * 1.08, 1.68, DZ + rh + 0.04), (1.24, 0.18, 0.08), 'wood', 1, bevel=0)
    RZ = 11.1
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 1.6, sy * 1.6, (DZ + RZ) / 2), (0.16, 0.16, RZ - DZ), 'wood', 2, bevel=0)
    K.add_tube(mb, [(0, 0, RZ), (0, 0, RZ + 0.15), (0, 0, 11.9)], [2.8, 2.8, 0.05], 4,
               lambda k, i: C('coral', 3 if i == 1 else 2), phase=math.pi / 4, cap_start_cell=C('coral', 1),
               cap_cell=C('coral', 2))
    box(mb, (0, 0, 11.95), (0.12, 0.12, 0.1), 'navy', bevel=0)
    tower = KK.build(mb, 'watchtower_climb_shell')
    # Kollision Turm (Fuesse, Plattform-Bruestung mit Oeffnung vorne)
    for sx in (-1, 1):
        for sy in (-1, 1):
            R.col('leg_%s%s' % ('l' if sx < 0 else 'r', 'b' if sy < 0 else 'f'), sx * b - 0.25, sx * b + 0.25,
                  sy * b - 0.25, sy * b + 0.25, 0.0, 4.5)
    R.col('rail_back', -1.75, 1.75, -1.75, -1.61, DZ, DZ + 1.08)
    R.col('rail_left', -1.75, -1.61, -1.61, 1.75, DZ, DZ + 1.08)
    R.col('rail_right', 1.61, 1.75, -1.61, 1.75, DZ, DZ + 1.08)
    R.col('rail_front_l', -1.75, -0.46, 1.61, 1.75, DZ, DZ + 1.08)
    R.col('rail_front_r', 0.46, 1.75, 1.61, 1.75, DZ, DZ + 1.08)
    R.walk_rect('walk_platform', -1.61, 1.61, -1.61, 1.61, DZ)
    return tower, DZ


def build_stair_tower(R, DZ):
    S = STAIR
    nf, nr, tr = S['flights'], S['risers'], S['tread']
    r = DZ / (nf * nr)
    yn0, yn1 = S['y_near']
    yf0, yf1 = S['y_far']
    run0, run1 = yn1, yn1 + (nr - 1) * tr
    assert abs(run1 - yf0) < 1e-6, (run1, yf0)
    X0, X1 = -1.05, 1.05
    mb = K.MB()
    # Pfosten
    post_y = (yn0, (yn0 + yf1) / 2, yf1)
    for x in (X0, X1):
        for y in post_y:
            BX(mb, x - 0.05, x + 0.05, y - 0.05, y + 0.05, 0, DZ + 1.05, 'metal_dark')
            R.col('stair_post_%d' % (len([c for c in R.cols if 'stair_post' in c[0]]) + 1), x - 0.05, x + 0.05,
                  y - 0.05, y + 0.05, 0, DZ + 1.05)
    for y in (yn0, yf1):
        BX(mb, X0 - 0.05, X1 + 0.05, y - 0.04, y + 0.04, 0.0, 0.12, 'metal_dark')
    steps = []
    z = 0.0
    for f in range(nf):
        lane = S['lanes'][f % 2]
        up = f % 2 == 0          # Laeufe 1/3 Richtung +Y (weg vom Turm), 2/4 Richtung -Y
        zs = f * nr * r
        lx0, lx1 = lane
        fl = []
        for j in range(1, nr):
            top = zs + j * r
            ya = run0 + (j - 1) * tr if up else run1 - j * tr
            yb = ya + tr
            BX(mb, lx0, lx1, ya, yb, top - 0.06, top, 'yellow' if j == 1 else 'metal', 0 if j == 1 else 1)
            steps.append(('f%d_%02d' % (f + 1, j), lx0, lx1, ya, yb, top))
            fl.append((ya, yb, top))
        # Wangen (schraeg) an beiden Seiten des Laufs
        za, zb = zs, zs + nr * r
        ya_, yb_ = (run0, run1) if up else (run1, run0)
        for x in (lx0 + 0.03, lx1 - 0.03):
            BEAM(mb, (x, ya_, za - 0.1), (x, yb_, zb - 0.1), 0.05, 0.2, 'metal_dark', x_hint=(1, 0, 0))
        # Handlauf aussen und innen
        for x in (X0 + 0.02 if lx0 < 0 else X1 - 0.02, 0.0):
            BEAM(mb, (x, ya_, za + 0.95), (x, yb_, zb + 0.95), 0.05, 0.05, 'yellow', x_hint=(1, 0, 0))
            BEAM(mb, (x, ya_, za + 0.5), (x, yb_, zb + 0.5), 0.03, 0.03, 'metal', x_hint=(1, 0, 0))
        # Begehung: Rampe ueber den ganzen Lauf (Hoehe linear) + Einzelstufen
        R.walk_rect('ramp_f%d' % (f + 1), lx0, lx1, run0, run1, za if up else zb, zb if up else za,
                    rise_dir=(0, 1) if up else (0, -1), empty=False)
        # Podest am Ende des Laufs
        lz = zb
        py0, py1 = (yf0, yf1) if up else (yn0, yn1)
        BX(mb, X0, X1, py0, py1, lz - 0.1, lz, 'metal', 1)
        BX(mb, X0, X1, py0 + 0.02, py1 - 0.02, lz - 0.22, lz - 0.1, 'metal_dark')
        name = 'landing_%d' % (f + 1)
        R.walk_rect('walk_' + name, X0, X1, py0, py1, lz)
        # Gelaender am Podest: Stirnseite, aussen zu
        ey = py1 if up else py0
        if not (f == nf - 1):
            BEAM(mb, (X0, ey, lz + 1.0), (X1, ey, lz + 1.0), 0.05, 0.05, 'yellow', x_hint=(0, 0, 1))
            BEAM(mb, (X0, ey, lz + 0.5), (X1, ey, lz + 0.5), 0.03, 0.03, 'metal', x_hint=(0, 0, 1))
            R.col('stair_rail_%d' % (f + 1), X0, X1, ey - 0.04, ey + 0.04, lz, lz + 1.05)
        else:
            for xa, xb in ((X0, -0.48), (0.48, X1)):
                BEAM(mb, (xa, ey, lz + 1.0), (xb, ey, lz + 1.0), 0.05, 0.05, 'yellow', x_hint=(0, 0, 1))
                BEAM(mb, (xa, ey, lz + 0.5), (xb, ey, lz + 0.5), 0.03, 0.03, 'metal', x_hint=(0, 0, 1))
                R.col('stair_rail_top_%s' % ('l' if xa < 0 else 'r'), xa, xb, ey - 0.04, ey + 0.04, lz, lz + 1.05)
        for x in (X0, X1):
            BEAM(mb, (x, py0, lz + 1.0), (x, py1, lz + 1.0), 0.05, 0.05, 'yellow', x_hint=(0, 0, 1))
            BEAM(mb, (x, py0, lz + 0.5), (x, py1, lz + 0.5), 0.03, 0.03, 'metal', x_hint=(0, 0, 1))
    # Aussen-Gelaender je Lauf und Podest als Kollision (Seiten)
    # Zugang zu Lauf 1 am Boden: links vorne (y_near) offen; Podest-Seiten erst ab Podesthoehe.
    R.col('stair_side_l', X0 - 0.06, X0 + 0.04, yn1, yf1, 0.0, DZ + 1.05)
    R.col('stair_side_r', X1 - 0.04, X1 + 0.06, yn0, yf1, 0.0, DZ + 1.05)
    for k in range(1, nf // 2 + 1):
        lz = 2 * k * nr * r
        R.col('stair_landing_side_l_%d' % k, X0 - 0.06, X0 + 0.04, yn0, yn1, lz, lz + 1.05)
    # Steg vom obersten Podest zur Plattform (durch die Bruestungsoeffnung)
    BX(mb, -0.46, 0.46, 1.6, yn0, DZ - 0.1, DZ, 'metal', 1)
    for x in (-0.46, 0.46):
        BEAM(mb, (x, 1.62, DZ + 1.0), (x, yn0, DZ + 1.0), 0.05, 0.05, 'yellow', x_hint=(0, 0, 1))
        R.col('bridge_rail_%s' % ('l' if x < 0 else 'r'), x - 0.03, x + 0.03, 1.75, yn0, DZ, DZ + 1.05)
    R.walk_rect('walk_bridge', -0.46, 0.46, 1.6, yn0, DZ)
    for name, x0, x1, y0, y1, top in steps:
        R.walk_rect('col_ramp_' + name, x0, x1, y0, y1, top)
    R.walk_rect('walk_ground_start', S['lanes'][0][0], S['lanes'][0][1], yn0, yn1, 0.0)
    o = KK.build(mb, 'stair_tower')
    R.objs.append(o)
    lane0 = S['lanes'][0]
    R.empty('stair_start', ((lane0[0] + lane0[1]) / 2, (yn0 + yn1) / 2, 0.0))
    R.empty('top_spawn', (0.0, 0.0, DZ))
    R.empty('top_hatch', (0.0, 1.68, DZ))
    return r, len(steps)


def spec_watchtower():
    R = Room(0.0)
    tower, DZ = build_watchtower_climb(R)
    rise, n = build_stair_tower(R, DZ)
    # far: Turm + Treppenturm ohne Gelaender/Stufen-Details -> Treppenturm als Quader-Gerippe
    mb = K.MB()
    S = STAIR
    for x in (-1.05, 1.05):
        for y in (S['y_near'][0], S['y_far'][1]):
            BX(mb, x - 0.05, x + 0.05, y - 0.05, y + 0.05, 0, DZ + 1.05, 'metal_dark')
    for f in range(S['flights']):
        lz = (f + 1) * S['risers'] * rise
        py0, py1 = (S['y_far'] if f % 2 == 0 else S['y_near'])
        BX(mb, -1.05, 1.05, py0, py1, lz - 0.15, lz, 'metal')
        lx0, lx1 = S['lanes'][f % 2]
        za, zb = f * S['risers'] * rise, lz
        ya, yb = (S['y_near'][1], S['y_far'][0]) if f % 2 == 0 else (S['y_far'][0], S['y_near'][1])
        BEAM(mb, ((lx0 + lx1) / 2, ya, za), ((lx0 + lx1) / 2, yb, zb), lx1 - lx0, 0.12, 'metal', x_hint=(1, 0, 0))
    far_stair = KK.build(mb, '_far_stair')
    tc = tower.copy()
    tc.data = tower.data.copy()
    link(tc)
    far_o = join([tc, far_stair], '_far')
    far = far_o.data
    bpy.data.objects.remove(far_o, do_unlink=True)
    door = None
    return dict(id='watchtower_climb', base='assets/models/buildings/watchtower.glb', big=False, shell=tower,
                far=far, stats={'parts': 0, 'cut': 0, 'removed': 0}, room=R, cav=None, door=door,
                view=((0, 2.2, 6.0), 20), base_budget=1500,
                stair={'risers': n + S['flights'], 'rise_m': round(rise, 4), 'tread_m': S['tread'],
                       'width_m': round(S['lanes'][0][1] - S['lanes'][0][0], 3), 'flights': S['flights'],
                       'landings': S['flights'], 'platform_z': DZ, 'opening_width_m': 0.92},
                note='Angelehnte Leiter des Originals ersetzt durch Treppenturm vor der Front (+Y); '
                     'Oeffnung in der vorderen Bruestung (0,92 m) mit Steg.')


SPECS = [spec_admin, spec_canteen, spec_gas_station, spec_trader, lambda: spec_worker_house('a'),
         lambda: spec_worker_house('b'), spec_water_tower, spec_site_office, spec_garage, spec_fuel_station,
         spec_log_yard, spec_watchtower]
SPEC_IDS = ['town_admin_open', 'town_canteen_open', 'town_gas_station_open', 'town_trader_open',
            'town_worker_house_a_open', 'town_worker_house_b_open', 'town_water_tower_open', 'site_office_open',
            'garage_hangar_open', 'fuel_station_open', 'log_yard_open', 'watchtower_climb']


# ------------------------------------------------------------------ Zusammenbau, Export, Manifest

def make_col_empty(name, c, h, yaw):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'CUBE'
    e.empty_display_size = 1.0
    e.location = Vector(c)
    e.scale = Vector(h)
    e.rotation_euler = (0, 0, yaw)
    link(e)
    return e


def mesh_check(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    flipped = sum(1 for f, n in zip(bm.faces, before) if f.normal.dot(n) < 0)
    degen = sum(1 for f in bm.faces if f.calc_area() < 1e-8)
    nonman = sum(1 for e in bm.edges if not e.is_manifold)
    bm.free()
    return {'flipped': flipped, 'degenerate': degen, 'non_manifold_edges': nonman}


def tris(objs):
    return sum(K.tri_count(o) for o in objs if o.type == 'MESH')


def assemble(spec):
    """Root-Node, Objekte, Empties. Gibt (export_objs, root, interior_objs, col_empties, info) zurueck."""
    mid = spec['id']
    R = spec['room']
    shell = spec['shell']
    shell.name = mid + '_shell'
    shell.data.name = mid + '_shell'
    interior = list(R.objs)
    if R.trim.f:
        trim = KK.build(R.trim, 'interior_trim')
        interior.append(trim)
    bpy.context.view_layer.update()
    arm = spec.get('arm')
    if arm is not None:
        root = arm
        root.name = mid
    else:
        root = bpy.data.objects.new(mid, None)
        link(root)
    for o in interior + spec.get('extra', []) + ([] if arm is not None else [shell]):
        if o.parent is None:
            mw = o.matrix_world.copy()
            o.parent = root
            o.matrix_world = mw
    cols = []
    for name, c, h, yaw in R.cols:
        e = make_col_empty(name, c, h, yaw)
        e.parent = root
        cols.append(e)
    walks = []
    for w in R.walk:
        if not w.get('empty', True):
            continue
        nm = w['name'] if w['name'].startswith('col_ramp') else 'col_floor_' + w['name'].replace('walk_', '')
        top = max(w['z0'], w['z1'])
        e = make_col_empty(nm, (w['c'][0], w['c'][1], top - 0.05), (w['h'][0], w['h'][1], 0.05), 0.0)
        e.parent = root
        walks.append(e)
    empties = []
    door = spec.get('door')
    if door:
        dx = (door['x0'] + door['x1']) / 2
        R.empty('entrance', (dx, door['y'], door['sill']))
        R.empty('spawn_inside', (dx, spec['cav'][3] - 1.0, door['sill']))
        R.empty('spawn_outside', (dx, door['y'] + 1.2, door['sill']))
    for name, (loc, rz) in R.empties.items():
        e = KK.empty(name, loc, rot=(0, 0, rz))
        e.parent = root
        empties.append(e)
    objs = [root] + ([shell] if arm is None else [shell]) + interior + spec.get('extra', []) + cols + walks + empties
    objs = list(dict.fromkeys(objs))
    return objs, root, interior, cols + walks, empties


def col_entries(R):
    out = []
    for name, c, h, yaw in R.cols:
        out.append({'name': name, 'center': to_godot(c), 'half': [round(h[0], 3), round(h[2], 3), round(h[1], 3)],
                    'yaw': round(yaw, 4)})
    return out


def walk_entries(R):
    out = []
    for w in R.walk:
        e = {'name': w['name'], 'center': to_godot((w['c'][0], w['c'][1], w['z0'])),
             'half': [round(w['h'][0], 3), round(w['h'][1], 3)], 'yaw': 0.0,
             'z0': round(w['z0'], 3), 'z1': round(w['z1'], 3)}
        if w['dir']:
            e['rise_dir'] = [w['dir'][0], -w['dir'][1]]
        out.append(e)
    return out


def bisect_copy(o, cut_z):
    c = o.copy()
    c.data = o.data.copy()
    c.parent = None
    c.data.transform(o.matrix_world)
    c.matrix_world = Matrix.Identity(4)
    c.hide_render = False
    link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, cut_z), plane_no=(0, 0, 1), clear_outer=True)
    bm.to_mesh(c.data)
    bm.free()
    return c


def render_panels(spec, meshes, interior, r, shots):
    bpy.context.view_layer.update()
    mid = spec['id']
    (cx, cy, cz), w = spec['view']
    door = spec.get('door')
    hum = None
    if door:
        hum = KK.human(door['x1'] + 0.6, door['y'] + 0.8, door['sill'] if door['sill'] < 0.6 else 0.1)
    t = KK.title('%s  (huelle %d / innen %d tris)' % (mid, r['tris']['shell'], r['tris']['interior']),
                 (cx, cy, cz + w * 0.34), w * 0.034, rot_z=math.radians(145))
    p = os.path.join(TMP, '_i_%02d.png' % len(shots))
    KK.render_view((cx, cy, cz), w, (800, 640), p)
    shots.append(p)
    KK.remove([t])
    # Schnitt
    if spec.get('cav') is not None:
        cut_z = spec.get('cut_z', spec['room'].F + 2.2)
        hidden = [o for o in meshes if not o.hide_render]
        copies = []
        for o in hidden:
            o.hide_render = True
            copies.append(bisect_copy(o, cut_z))
        cav = spec['cav']
        if spec.get('cut_view'):
            (vx, vy, vz), vw = spec['cut_view']
        else:
            vx, vy = (cav[0] + cav[1]) / 2, (cav[2] + cav[3]) / 2
            vz = spec['room'].F + 0.8
            vw = max(cav[1] - cav[0], cav[3] - cav[2]) * 1.45 + 1.0
        t = KK.title('%s  Schnitt z=%.2f' % (mid, cut_z), (vx, vy, vz + vw * 0.36), vw * 0.034,
                     rot_z=math.radians(145))
        p = os.path.join(TMP, '_i_%02d.png' % len(shots))
        KK.render_view((vx, vy, vz), vw, (800, 640), p, elev_deg=52)
        shots.append(p)
        KK.remove(copies + [t])
        for o in hidden:
            o.hide_render = False
    else:
        t = KK.title('%s  Treppe (Seite)' % mid, (cx, cy, cz + w * 0.34), w * 0.034, rot_z=math.radians(235))
        p = os.path.join(TMP, '_i_%02d.png' % len(shots))
        KK.render_view((cx, cy, cz), w, (800, 640), p, elev_deg=15, yaw_deg=235)
        shots.append(p)
        KK.remove([t])
    if hum:
        KK.remove([hum])


def debug_views(spec, dbg_dir):
    """Perspektivische Innenansichten mit Rueckseiten-Culling (Loecher in der Huelle sichtbar machen)."""
    import kahl_preview as P
    os.makedirs(dbg_dir, exist_ok=True)
    cam = P.setup_scene(640, 480)
    sc = bpy.context.scene
    sc.display.shading.show_backface_culling = True
    cam.data.type = 'PERSP'
    cam.data.lens = 16
    cam.data.clip_start = 0.05
    R = spec['room']
    out = []
    views = []
    if spec.get('door'):
        d = spec['door']
        dx = (d['x0'] + d['x1']) / 2
        eye = Vector((dx, spec['cav'][3] - 1.0, d['sill'] + 1.6))
        views = [('back', eye, 180), ('door', Vector((dx, spec['cav'][2] + 0.6, d['sill'] + 1.6)), 0),
                 ('out', Vector((dx, d['y'] + 4.0, d['sill'] + 1.6)), 180)]
    else:
        views = [('stair', Vector((-0.5, 2.7, 1.6)), 0), ('top', Vector((0, -1.2, 9.26 + 1.6)), 0),
                 ('mid', Vector((0.5, 5.5, 4.63 + 1.6)), 180)]
    for name, eye, yaw in views:
        cam.location = eye
        cam.rotation_euler = (math.radians(85), 0, math.radians(yaw))
        p = os.path.join(dbg_dir, '%s_%s.png' % (spec['id'], name))
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        out.append(p)
    sc.display.shading.show_backface_culling = False
    cam.data.type = 'ORTHO'
    return out


def run(out_dir, prev_dir, do_export=True, do_preview=True, only=None, dbg=None):
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(out_dir, exist_ok=True)
    man_path = os.path.join(out_dir, 'manifest.json')
    manifest = {'generated_by': 'scripts/blender/interior_kit.py', 'license': 'CC0',
                'coords': 'col/walk/door/empties_godot: Godot-Koordinaten des Modells (x, y oben, z = -Blender-y), '
                          'Front/Tuer zeigt nach Godot -Z. size/min/max_xyz wie die uebrigen Manifeste in Blender-'
                          'Achsen (Z oben).',
                'col_usage': 'col: blockierende Quader. WallBoxes.add(center.x, center.z, half.x, half.z, yaw) '
                             '(nach der Gebaeude-Transformation). Hoehe: center.y +- half.y. Im GLB als Empties '
                             'col_* (Location = Mitte, Scale = halbe Ausdehnung in Blender-Achsen, nur um Z gedreht).',
                'walk_usage': 'walk: begehbare Rechtecke mit Oberkante z0 (flach: z0 = z1). Rampen: z0 am Anfang, '
                              'z1 am Ende in Richtung rise_dir (Godot x/z). col_ramp_* = einzelne Treppenstufen, '
                              'ramp_* = derselbe Lauf als durchgehende Rampe. Im GLB als flache Empties '
                              'col_floor_* / col_ramp_* (Oberseite = Lauf-/Bodenhoehe).',
                'models': {}}
    if only and os.path.exists(man_path):
        with open(man_path, encoding='utf-8') as fh:
            manifest['models'].update(json.load(fh).get('models', {}))
    shots = []
    summary = []
    for mk, mid in zip(SPECS, SPEC_IDS):
        if only and mid not in only:
            continue
        purge()
        big = not (mid.startswith('site_') or mid.startswith('garage_') or mid.startswith('fuel_') or
                   mid.startswith('log_') or mid.startswith('watchtower'))
        set_palette(big)
        spec = mk()
        objs, root, interior, cols, empties = assemble(spec)
        R = spec['room']
        shell = spec['shell']
        extra = spec.get('extra', [])
        t_shell = tris([shell] + extra)
        t_int = tris(interior)
        print('BREAKDOWN', spec['id'], sorted(((K.tri_count(o), o.name) for o in interior), reverse=True)[:14])
        far_obj = bpy.data.objects.new(spec['id'] + '_far', spec['far'])
        link(far_obj)
        far_obj.hide_render = True
        t_far = tris([far_obj] + ([] if spec['id'] != 'log_yard_open' else extra))
        meshes = [o for o in [shell] + interior + extra if o.type == 'MESH']
        rep = KK.report(meshes, INTERIOR_BUDGET)
        r = {'tris': {'shell': t_shell, 'interior': t_int, 'total': t_shell + t_int, 'far': t_far},
             'interior_budget': INTERIOR_BUDGET, 'ok': t_int <= INTERIOR_BUDGET,
             'size_xyz': rep['size_xyz'], 'min_xyz': rep['min_xyz'], 'max_xyz': rep['max_xyz'],
             'base_model': spec['base'], 'palette': 'build_palette 256x256' if big else 'kit_palette 64x64',
             'hollow': spec['stats'], 'check_shell': mesh_check(shell)}
        door = spec.get('door')
        if door:
            dx = (door['x0'] + door['x1']) / 2
            r['door'] = {'center': to_godot((dx, door['y'], door['sill'])), 'width': round(door['x1'] - door['x0'], 3),
                         'height': round(door['top'] - door['sill'], 3), 'sill': door['sill'], 'normal': [0, 0, -1],
                         'x_range': [door['x0'], door['x1']]}
            r['floor_z'] = R.F
            r['ceiling_z'] = spec['cav'][5]
            r['wall_thickness'] = WALL
        if spec.get('gate'):
            g = spec['gate']
            r['gate'] = {'center': to_godot(((g['x0'] + g['x1']) / 2, g['y'], g['sill'])),
                         'width': g['x1'] - g['x0'], 'height': g['top'] - g['sill'], 'object': g['object'],
                         'action': g['action'], 'col': 'col_gate (entfernen, solange das Tor offen ist)'}
        if spec.get('stair'):
            r['stair'] = spec['stair']
        if spec.get('note'):
            r['note'] = spec['note']
        r['objects'] = {'shell': shell.name, 'interior': [o.name for o in interior], 'lights': R.lights,
                        'extra': [o.name for o in extra]}
        r['empties'] = {n: [round(v, 3) for v in loc] for n, (loc, rz) in R.empties.items()}
        r['empties_godot'] = {n: to_godot(loc) for n, (loc, rz) in R.empties.items()}
        r['col'] = col_entries(R)
        r['walk'] = walk_entries(R)
        if spec.get('arm') is not None:
            arm = spec['arm']
            r['actions'] = [t.name for t in arm.animation_data.nla_tracks] if arm.animation_data else []
        if do_export:
            path = os.path.join(out_dir, spec['id'] + '.glb')
            anim = spec.get('arm') is not None
            if anim:
                KK.rest_pose(spec['arm'])
            KK.export(objs, path, animations=anim)
            r['glb'] = KK.verify_glb(path)
            r['glb']['nodes'] = len(r['glb']['nodes'])
            fpath = os.path.join(out_dir, spec['id'] + '_far.glb')
            far_objs = [far_obj]
            if spec['id'] == 'log_yard_open':
                fr = bpy.data.objects.new(spec['id'] + '_far_root', None)
                link(fr)
                far_obj.parent = fr
                pc = []
                for pobj in extra:
                    c = pobj.copy()
                    c.parent = fr
                    link(c)
                    pc.append(c)
                far_objs = [fr, far_obj] + pc
            KK.export(far_objs, fpath, animations=False)
            r['far_glb'] = os.path.basename(fpath)
        r['file'] = spec['id'] + '.glb'
        manifest['models'][spec['id']] = r
        summary.append((spec['id'], r['tris'], r['ok'], spec['stats'], r['check_shell']))
        print('REPORT', spec['id'], json.dumps({k: r[k] for k in ('tris', 'ok', 'hollow', 'check_shell')}))
        if do_preview:
            render_panels(spec, meshes, interior, r, shots)
        if dbg:
            debug_views(spec, dbg)
    if do_export:
        manifest['models'] = dict(sorted(manifest['models'].items()))
        with open(man_path, 'w', encoding='utf-8') as fh:
            json.dump(manifest, fh, indent=1, ensure_ascii=False)
    if do_preview and shots:
        name = 'preview_interiors.png' if not only else 'preview_interiors_partial.png'
        KK.grid_images(shots, os.path.join(prev_dir if not only else TMP, name), 4, max_width=3200)
    print('SUMMARY', json.dumps(summary))
    return manifest


if __name__ == '__main__' and '--' in sys.argv:
    _args = sys.argv[sys.argv.index('--') + 1:]
    _pos = [a for a in _args if '=' not in a and a not in ('noexport', 'nopreview')]
    _out = os.path.abspath(_pos[0]) if _pos else os.path.join(ROOT, 'assets', 'models', 'interiors')
    _prev = os.path.abspath(_pos[1]) if len(_pos) > 1 else os.path.join(ROOT, 'docs', 'art')
    _only = [a[5:] for a in _args if a.startswith('only=')]
    _only = _only[0].split(',') if _only else None
    _dbg = [a[6:] for a in _args if a.startswith('debug=')]
    run(_out, _prev, 'noexport' not in _args, 'nopreview' not in _args, _only, _dbg[0] if _dbg else None)
    print('DONE')
