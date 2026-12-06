"""Cut All the Trees - Basis-Fassade: Modulbausatz fuer die Aussenhaut der Basis (User-Wunsch 2026-12-06)
nach docs/art/ref/fassade/{gesamt_aussen,module,blick_balkon}.png. Eigene Arbeit, CC0, prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_fassade.py -- [noexport] [<name> ...]
Ohne Namen werden alle Module gebaut und nach assets/models/base/fassade/ exportiert.

Konventionen: Meter, Blender Z-up, Front (aussen) = +Y (Godot -Z), Ursprung unten mittig auf der Wandebene
(y = 0 ist die Aussenflaeche der Kit-Wand). Wandmodule sind 2 m breit (x -1..1), 2 m hoch (z 0..2) und
stossfrei kachelbar (an den Seitenkanten buendig, nichts ragt ueber x = +-1). Pfeiler sind 0,5 x 0,5 m,
Dachkante und Sockel 2 m lang. Props stehen mit der Rueckseite auf y = 0. Flat-Shading, ein Mesh je Modul,
<= 400 Dreiecke; Fensterflaechen im Material-Slot "kit_mat_emit" (warmes Innenlicht, Godot macht sie leuchtend).

Module: beton_2m wellblech_2m paneel_dunkel_2m fenster_2m glas_2m eckpfeiler_2m dachkante_2m fallrohr_2m
        rohre_2m sockel_warn_2m klima lueftung wandlampe antenne schuessel pflanzkuebel
"""

import math
import os
import sys

import bpy  # noqa: F401
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
sys.path.insert(0, _HERE)
import werk_common as W  # noqa: E402

KK, K = W.KK, W.K
# Die Palette ist mit 126 von 128 Einzelfarben fast voll: nur vorhandene Farben nutzen (Tuerkis = Familie 'turq').
KK.use_big_palette()
C = KK.C
V = Vector
TAU = 2 * math.pi
OUT_DIR = 'base/fassade'


# ------------------------------------------------------------------ Helfer

def B(mb, x0, x1, y0, y1, z0, z1, name, base=3, emit=False):
    """Quader aus Min/Max-Koordinaten."""
    KK.box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), name, base,
           bevel=0, emit=emit)


def cyl(mb, a, b, r, sides, name, base=3, cap=True):
    W.cylinder(mb, a, b, r, sides, name, base, cap)


def clip_x(poly, lo=-1.0, hi=1.0):
    """Sutherland-Hodgman gegen x in [lo, hi] (Polygon als Liste (x, z))."""
    def clip(pts, keep, inter):
        out = []
        for i, p in enumerate(pts):
            q = pts[(i + 1) % len(pts)]
            if keep(p):
                out.append(p)
            if keep(p) != keep(q):
                out.append(inter(p, q))
        return out
    pts = clip(poly, lambda p: p[0] >= lo, lambda p, q: (lo, p[1] + (q[1] - p[1]) * (lo - p[0]) / (q[0] - p[0])))
    return clip(pts, lambda p: p[0] <= hi, lambda p, q: (hi, p[1] + (q[1] - p[1]) * (hi - p[0]) / (q[0] - p[0])))


def front_poly(mb, pts, y, cell):
    """Flaeche in der Ebene y (Normale +Y) aus (x, z)-Punkten."""
    if len(pts) >= 3:
        W.quad(mb, [(x, y, z) for x, z in pts], cell, (0, y - 1.0, 1.0))


# ------------------------------------------------------------------ Wandmodule (2 x 2 m)

def beton():
    mb = K.MB()
    B(mb, -1, 1, 0, 0.10, 0.08, 1.92, 'concrete', 3)
    B(mb, -1, 1, 0, 0.15, 0.0, 0.08, 'concrete', 2)             # Fuss
    B(mb, -1, 1, 0, 0.15, 1.92, 2.0, 'concrete', 5)             # Kopfleiste
    B(mb, -1, 1, 0.10, 0.105, 0.98, 1.02, 'concrete', 1)         # Querfuge
    for x in (-0.5, 0.5):                                        # Plattenfugen
        B(mb, x - 0.012, x + 0.012, 0.10, 0.105, 0.08, 0.98, 'concrete', 1)
        B(mb, x - 0.012, x + 0.012, 0.10, 0.105, 1.02, 1.92, 'concrete', 1)
    for x in (-0.5, 0.5):                                        # Rostspuren an den Klammern
        B(mb, x - 0.02, x + 0.02, 0.105, 0.11, 0.3, 0.95, 'rust', 1)
        B(mb, x - 0.03, x + 0.03, 0.105, 0.115, 0.95, 1.0, 'steel', 2)
        B(mb, x - 0.03, x + 0.03, 0.105, 0.115, 1.0, 1.05, 'steel', 2)
    B(mb, 0.15, 0.19, 0.105, 0.108, 1.2, 1.8, 'rust', 1)
    B(mb, -0.8, -0.76, 0.105, 0.108, 0.4, 0.9, 'rust', 1)
    return mb


def wellblech():
    mb = K.MB()
    n, p = 20, 0.1
    for k in range(n):
        x0 = -1 + k * p
        for (xa, ya, xb, yb, nm) in ((x0, 0.0, x0 + p / 2, 0.07, ('turq', 2)), (x0 + p / 2, 0.07, x0 + p, 0.0, ('turq', 1))):
            W.quad(mb, [(xa, ya, 0.1), (xb, yb, 0.1), (xb, yb, 1.9), (xa, ya, 1.9)], C(*nm), ((xa + xb) / 2, -1.0, 1.0))
    B(mb, -1, 1, 0, 0.09, 0.0, 0.1, 'turq', 0)
    B(mb, -1, 1, 0, 0.09, 1.9, 2.0, 'turq', 0)
    for x, w in ((-0.62, 0.05), (0.18, 0.04), (0.74, 0.06)):     # Rostfahnen unten
        B(mb, x, x + w, 0.075, 0.08, 0.1, 0.4, 'rust', 1)
    return mb


def paneel_dunkel():
    mb = K.MB()
    B(mb, -1, 1, 0, 0.08, 0.0, 2.0, 'coal_light', 3)
    for z in (0.66, 1.33):
        B(mb, -1, 1, 0.08, 0.095, z - 0.015, z + 0.015, 'coal', 2)
    B(mb, -0.012, 0.012, 0.08, 0.095, 0.0, 2.0, 'coal', 3)
    for x in (-0.9, 0.9):
        for z in (0.2, 1.0, 1.8):
            B(mb, x - 0.03, x + 0.03, 0.08, 0.11, z - 0.03, z + 0.03, 'steel', 2)
    return mb


def fenster():
    """Fensterband-Modul: Betonlaibung, dunkler Rahmen, Mittelsprosse, warmes Innenlicht, Sohlbank."""
    mb = K.MB()
    B(mb, -1, 1, 0, 0.12, 0.0, 0.12, 'concrete', 3)
    B(mb, -1, 1, 0, 0.12, 1.88, 2.0, 'concrete', 3)
    B(mb, -1, -0.93, 0, 0.12, 0.12, 1.88, 'concrete', 3)
    B(mb, 0.93, 1, 0, 0.12, 0.12, 1.88, 'concrete', 3)
    B(mb, -1, 1, 0, 0.22, 0.0, 0.05, 'concrete', 4)                  # Sohlbank (vorstehend)
    B(mb, -0.93, 0.93, 0.0, 0.14, 0.12, 0.2, 'coal_light', 2)          # Rahmen unten/oben
    B(mb, -0.93, 0.93, 0.0, 0.14, 1.80, 1.88, 'coal_light', 2)
    B(mb, -0.93, -0.85, 0.0, 0.14, 0.2, 1.8, 'coal_light', 2)
    B(mb, 0.85, 0.93, 0.0, 0.14, 0.2, 1.8, 'coal_light', 2)
    B(mb, -0.03, 0.03, 0.0, 0.14, 0.2, 1.8, 'coal_light', 2)           # Mittelsprosse
    for x0, x1 in ((-0.85, -0.03), (0.03, 0.85)):                       # Scheiben mit Innenlicht
        B(mb, x0, x1, 0.02, 0.04, 0.2, 1.8, 'sunset_yellow', 3, emit=True)
        B(mb, x0 + 0.1, x1 - 0.1, 0.04, 0.05, 1.5, 1.56, 'light', 3, emit=True)   # Leuchtstoffband
        B(mb, x0 + 0.15, x1 - 0.15, 0.04, 0.06, 0.2, 0.62, 'lamp_amber', 3, emit=True)  # Mobiliar
    B(mb, -0.93, -0.88, 0.0, 0.16, 0.04, 0.12, 'steel', 3)             # Konsolen unter der Sohlbank
    B(mb, 0.88, 0.93, 0.0, 0.16, 0.04, 0.12, 'steel', 3)
    return mb


def glas():
    """Glasfront des Obergeschosses: dunkle Rahmen, ein Riegel, Pfosten an beiden Kanten, warmes Licht."""
    mb = K.MB()
    B(mb, -1, 1, 0, 0.16, 0.0, 0.1, 'coal', 3)
    B(mb, -1, 1, 0, 0.16, 1.9, 2.0, 'coal', 3)
    B(mb, -1, -0.95, 0, 0.16, 0.1, 1.9, 'coal', 3)
    B(mb, 0.95, 1, 0, 0.16, 0.1, 1.9, 'coal', 3)
    B(mb, -0.95, 0.95, 0, 0.13, 0.97, 1.03, 'coal', 3)
    B(mb, -0.02, 0.02, 0, 0.13, 0.1, 1.9, 'coal', 3)
    for z0, z1 in ((0.1, 0.97), (1.03, 1.9)):
        for x0, x1 in ((-0.95, -0.02), (0.02, 0.95)):
            B(mb, x0, x1, 0.02, 0.03, z0, z1, 'lamp_amber', 3, emit=True)
    B(mb, -0.8, 0.8, 0.03, 0.04, 1.62, 1.66, 'light', 3, emit=True)
    B(mb, -0.8, 0.8, 0.03, 0.04, 0.66, 0.7, 'light', 3, emit=True)
    return mb


# ------------------------------------------------------------------ Eckpfeiler, Dachkante, Sockel

def eckpfeiler():
    mb = K.MB()
    h = 0.25
    B(mb, -h, h, -h, h, 0.0, 2.0, 'concrete', 3)
    for z in (0.0, 1.0, 2.0 - 0.04):
        B(mb, -h - 0.01, h + 0.01, -h - 0.01, h + 0.01, z, z + 0.04, 'concrete', 1)
    for sx, sy in ((-1, 0), (1, 0), (0, -1), (0, 1)):          # Plattenfuge je Seite
        e = 0.0 if sy == 0 else 0.0
        if sx:
            B(mb, sx * (h + 0.005) - 0.005, sx * (h + 0.005) + 0.005, -0.012, 0.012, 0.04, 0.96, 'concrete', 1)
            B(mb, sx * (h + 0.005) - 0.005, sx * (h + 0.005) + 0.005, -0.012, 0.012, 1.04, 1.96, 'concrete', 1)
        else:
            B(mb, -0.012, 0.012, sy * (h + 0.005) - 0.005, sy * (h + 0.005) + 0.005, 0.04, 0.96, 'concrete', 1)
            B(mb, -0.012, 0.012, sy * (h + 0.005) - 0.005, sy * (h + 0.005) + 0.005, 1.04, 1.96, 'concrete', 1)
    return mb


def dachkante():
    """z = 0 ist die Oberkante der Wand. Beton-Attika, tuerkises Abdeckblech, Regenrinne mit Haltern."""
    mb = K.MB()
    B(mb, -1, 1, 0, 0.30, 0.0, 0.42, 'concrete', 3)
    B(mb, -1, 1, -0.02, 0.38, 0.42, 0.48, 'turq', 1)                # Abdeckblech
    B(mb, -1, 1, 0.38, 0.40, 0.42, 0.48, 'turq', 0)
    # Regenrinne unter der Kante: Boden, Aussenlippe, Rueckwand
    B(mb, -1, 1, 0.10, 0.34, -0.14, -0.10, 'coal', 3)
    B(mb, -1, 1, 0.31, 0.34, -0.10, 0.0, 'coal', 4)
    B(mb, -1, 1, 0.10, 0.13, -0.10, 0.0, 'coal', 2)
    for x in (-0.75, 0.0, 0.75):
        B(mb, x - 0.02, x + 0.02, 0.04, 0.36, -0.17, -0.14, 'steel', 3)
    return mb


def sockel():
    """Sockel 0,5 m hoch mit gelb-schwarzen Warnstreifen (Periode 0,5 m, 45 Grad), Betonkappe."""
    mb = K.MB()
    B(mb, -1, 1, 0, 0.10, 0.0, 0.4, 'black', 3)
    for k in range(-1, 5):
        xa = -1 + 0.5 * k
        pts = [(xa, 0.0), (xa + 0.25, 0.0), (xa + 0.25 + 0.4, 0.4), (xa + 0.4, 0.4)]
        front_poly(mb, clip_x(pts), 0.101, C('signal', 3))
    B(mb, -1, 1, 0, 0.14, 0.4, 0.5, 'concrete', 4)
    return mb


# ------------------------------------------------------------------ Rohre, Kabel, Technik

def fallrohr():
    mb = K.MB()
    cyl(mb, (0, 0.12, 0.0), (0, 0.12, 2.0), 0.055, 8, 'coal', 3, False)
    for z in (0.15, 0.85, 1.55):
        cyl(mb, (0, 0.12, z), (0, 0.12, z + 0.05), 0.075, 8, 'steel', 3)
        B(mb, -0.07, 0.07, 0.0, 0.07, z, z + 0.05, 'steel', 2)
    return mb


def rohre():
    """Zwei senkrechte Rohre (tuerkis, grau) und eine Kabeltrasse mit Buendel."""
    mb = K.MB()
    cyl(mb, (-0.55, 0.12, 0.0), (-0.55, 0.12, 2.0), 0.07, 8, 'turq', 0, False)
    cyl(mb, (-0.25, 0.12, 0.0), (-0.25, 0.12, 2.0), 0.06, 8, 'steel', 3, False)
    for z in (0.2, 1.1, 1.8):
        cyl(mb, (-0.55, 0.12, z), (-0.55, 0.12, z + 0.05), 0.09, 8, 'steel', 4)
        cyl(mb, (-0.25, 0.12, z), (-0.25, 0.12, z + 0.05), 0.08, 8, 'steel', 4)
    B(mb, 0.22, 0.74, 0.0, 0.06, 0.0, 2.0, 'steel', 3)                  # Trasse
    for x in (0.32, 0.48, 0.64):
        cyl(mb, (x, 0.1, 0.0), (x, 0.1, 2.0), 0.035, 6, 'coal', 3, False)
    for z in (0.3, 0.95, 1.6):
        B(mb, 0.2, 0.76, 0.0, 0.16, z, z + 0.04, 'steel', 4)
    return mb


def klima():
    """Klimageraet (Aussengeraet) an Konsolen: Gehaeuse, Luefter mit Gitter und Schaufeln, Anschlusskasten."""
    mb = K.MB()
    B(mb, -0.47, 0.47, 0.10, 0.46, 0.14, 0.86, 'cab_cream', 3)
    B(mb, 0.18, 0.43, 0.46, 0.47, 0.22, 0.78, 'cab_cream', 2)           # Blende rechts
    cyl(mb, (-0.14, 0.46, 0.5), (-0.14, 0.53, 0.5), 0.29, 12, 'coal', 3)   # Luefterkorb
    cyl(mb, (-0.14, 0.53, 0.5), (-0.14, 0.545, 0.5), 0.05, 8, 'steel', 3)
    for a in (0.0, 1.0, 2.0):
        ang = a * math.pi / 3
        W.beam(mb, V((-0.14, 0.535, 0.5)), V((-0.14 + 0.27 * math.cos(ang), 0.535, 0.5 + 0.27 * math.sin(ang))), 0.03, 0.01, 'steel', 4)
        W.beam(mb, V((-0.14, 0.535, 0.5)), V((-0.14 - 0.27 * math.cos(ang), 0.535, 0.5 - 0.27 * math.sin(ang))), 0.03, 0.01, 'steel', 4)
    for sx in (-0.34, 0.34):                                             # Konsolen
        B(mb, sx - 0.03, sx + 0.03, 0.0, 0.40, 0.08, 0.14, 'steel', 2)
        W.beam(mb, V((sx, 0.04, 0.0)), V((sx, 0.38, 0.12)), 0.05, 0.04, 'steel', 2, (1, 0, 0))
    B(mb, 0.47, 0.57, 0.15, 0.36, 0.45, 0.75, 'steel', 3)               # Kasten rechts
    return mb


def lueftung():
    mb = K.MB()
    B(mb, -0.5, 0.5, 0.0, 0.05, 0.0, 0.6, 'coal_light', 3)
    for k in range(6):
        z = 0.06 + k * 0.085
        B(mb, -0.44, 0.44, 0.05, 0.09, z, z + 0.05, 'coal', 3)
        B(mb, -0.44, 0.44, 0.09, 0.105, z + 0.02, z + 0.05, 'coal', 5)
    for x in (-0.46, 0.46):
        for z in (0.04, 0.56):
            B(mb, x - 0.015, x + 0.015, 0.05, 0.065, z - 0.015, z + 0.015, 'steel', 4)
    return mb


def wandlampe():
    mb = K.MB()
    B(mb, -0.11, 0.11, 0.0, 0.03, 0.0, 0.2, 'coal', 3)
    B(mb, -0.11, 0.11, 0.03, 0.14, 0.04, 0.2, 'coal_light', 3)
    B(mb, -0.09, 0.09, 0.03, 0.13, 0.0, 0.04, 'light', 3, emit=True)
    return mb


def antenne():
    mb = K.MB()
    B(mb, -0.3, 0.3, -0.3, 0.3, 0.0, 0.08, 'concrete', 3)
    cyl(mb, (0, 0, 0.08), (0, 0, 3.4), 0.04, 6, 'steel', 3)
    for z, w in ((1.6, 0.7), (2.3, 0.5), (3.0, 0.35)):
        B(mb, -w / 2, w / 2, -0.015, 0.015, z, z + 0.03, 'steel', 4)
        B(mb, -0.015, 0.015, -w / 2, w / 2, z - 0.01, z + 0.02, 'steel', 4)
    B(mb, -0.04, 0.04, -0.04, 0.04, 3.4, 3.46, 'red', 3, emit=True)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        W.beam(mb, V((sx * 0.25, sy * 0.25, 0.08)), V((0, 0, 1.2)), 0.03, 0.03, 'steel', 2)
    return mb


def schuessel():
    mb = K.MB()
    B(mb, -0.25, 0.25, -0.25, 0.25, 0.0, 0.06, 'concrete', 3)
    cyl(mb, (0, 0, 0.06), (0, 0, 0.7), 0.05, 6, 'steel', 3)
    # Schale: nach Suedosten (+Y) geneigter Trichter aus einem Kegelstumpf
    ctr = V((0, 0, 0.95))
    ax = V((0, 0.6, 0.8)).normalized()
    W.cylinder(mb, ctr, ctr + ax * 0.16, 0.03, 10, 'white', 3, True, r2=0.62, cap_name='steel')
    W.beam(mb, ctr + ax * 0.12, ctr + ax * 0.75, 0.025, 0.025, 'coal', 3)
    B(mb, ctr.x - 0.05, ctr.x + 0.05, ctr.y + ax.y * 0.7 - 0.05, ctr.y + ax.y * 0.7 + 0.05,
      ctr.z + ax.z * 0.7 - 0.04, ctr.z + ax.z * 0.7 + 0.04, 'coal', 3)
    return mb


def pflanzkuebel():
    """Sechseckiger Betonkuebel mit Erde und Blattbuendel (Referenz blick_balkon: Pflanze links)."""
    mb = K.MB()
    pts = [V((0.3 * math.cos(TAU * k / 6), 0.3 * math.sin(TAU * k / 6), 0.0)) for k in range(6)]
    W.prism(mb, pts, (0, 0, 0.5), 'concrete', 3)
    top = [p * 0.84 + V((0, 0, 0.5)) for p in pts]
    W.prism(mb, top, (0, 0, -0.04), 'soil', 3)
    leaf_c = [('leaf', 3), ('green', 4), ('leaf', 4), ('green', 3), ('leaf', 2)]
    for i, (ang, lean, ln, wd) in enumerate(((10, 0.45, 0.62, 0.12), (75, 0.6, 0.55, 0.11), (140, 0.4, 0.68, 0.13),
                                             (205, 0.55, 0.5, 0.11), (270, 0.35, 0.7, 0.12), (330, 0.6, 0.5, 0.1))):
        a = math.radians(ang)
        d = V((math.cos(a) * lean, math.sin(a) * lean, 1.0)).normalized()
        base = V((math.cos(a) * 0.06, math.sin(a) * 0.06, 0.48))
        tip = base + d * ln
        side = d.cross(V((0, 0, 1))).normalized() * wd
        mid = base + d * ln * 0.45
        nm, sh = leaf_c[i % len(leaf_c)]
        cell = C(nm, sh)
        idx = [mb.vert(p) for p in (base, mid + side, tip, mid - side)]
        mb.face(idx, cell, False)
        mb.face(list(reversed(idx)), cell, False)
    return mb


MODULES = {
    'fassade_beton_2m': beton, 'fassade_wellblech_2m': wellblech, 'fassade_paneel_dunkel_2m': paneel_dunkel,
    'fassade_fenster_2m': fenster, 'fassade_glas_2m': glas, 'fassade_eckpfeiler_2m': eckpfeiler,
    'fassade_dachkante_2m': dachkante, 'fassade_fallrohr_2m': fallrohr, 'fassade_rohre_2m': rohre,
    'fassade_sockel_warn_2m': sockel, 'fassade_klima': klima, 'fassade_lueftung': lueftung,
    'fassade_wandlampe': wandlampe, 'fassade_antenne': antenne, 'fassade_schuessel': schuessel,
    'fassade_pflanzkuebel': pflanzkuebel,
}

if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _names = [a for a in _args if a in MODULES] or list(MODULES)
    _noexport = 'noexport' in _args
    _bad = []
    for _n in _names:
        spec = {'name': _n, 'dir': OUT_DIR, 'budget': (0, 400), 'parts': [(_n, MODULES[_n](), None)]}
        _r = W.build_model(spec, do_export=not _noexport, do_preview=False)
        if not _r['ok']:
            _bad.append((_n, _r['tris']))
    print('FASSADE_DONE', len(_names), 'BAD', _bad)
