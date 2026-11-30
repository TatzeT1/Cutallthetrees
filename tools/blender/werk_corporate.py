"""KAHLSCHLAG – Paket E: Kulisse und Gags fuers Basislager (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_corporate.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/props/corporate/<id>.glb, manifest.json, Einzelvorschauen
docs/art/werk/props_corporate/<id>.png und den Bogen docs/art/preview_werk_corporate.png.

Statische Requisiten (keine Animation), Meter, Front = +Y, Ursprung unten mittig.
Ausnahme motivation_poster_a/b/c: Ursprung = Unterkante MITTE der RUECKSEITE (y = 0), das Bild
schaut nach +Y -> direkt an eine Wand haengen (Wandflaeche = Ebene y = 0).
Eigene Objekte zum Tauschen/Bewegen in Godot:
  coffee_machine   Empty "steam" (Spitze der Dampflanze)
  ribbon_cutting   "ribbon" (Band, Ursprung Bandmitte), "scissors" (Schere, Ursprung Drehbolzen)
  donation_check   "amount_field" (leeres Betragsfeld, Material billboard_face, Ursprung Feldmitte;
                   Flaeche schaut wie der Scheck leicht nach oben gekippt nach +Y)
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
K, KK, C, box = W.K, W.KK, W.C, W.box
DIR = 'props/corporate'
TAU = 2 * math.pi
BUDGET = (0, 1500)


def disc(mb, center, r, sides, name, base=3, thick=0.004, normal=(0, 1, 0)):
    """Flache Scheibe (Plakette, Sonne, Gedankenblase), schaut nach `normal`."""
    W.lathe(mb, W.axis_M(center, normal), [(0, 0), (r, 0), (r, thick), (0, thick)], sides,
            [C(name, base - 1) if KK.PAL.has_family(name) else C(name), C(name, base) if KK.PAL.has_family(name)
             else C(name), C(name, base + 1) if KK.PAL.has_family(name) else C(name)])


def half_disc(mb, center, r, sides, cell, y):
    """Halbkreis (Sonne am Horizont) in der XZ-Ebene, schaut nach +Y."""
    c = Vector(center)
    ctr = mb.vert((c.x, y, c.z))
    rim = [mb.vert((c.x + math.cos(math.pi * k / sides) * r, y, c.z + math.sin(math.pi * k / sides) * r))
           for k in range(sides + 1)]
    for k in range(sides):
        mb.face([ctr, rim[k], rim[k + 1]], cell, False, inside=(c.x, y - 0.01, c.z))


def spec(name, parts, empties=(), view=None, budget=BUDGET):
    return {'name': name, 'dir': DIR, 'budget': budget, 'parts': parts, 'empties': list(empties),
            'view': view or {'yaw': 145, 'elev': 20}}


# ------------------------------------------------------------------ PR-Aufsteller

def pr_board():
    mb = K.MB()
    # Kassette mit Fuessen, Stange hinten, Panel
    box(mb, (0, 0, 0.06), (0.9, 0.2, 0.1), 'chrome', bevel=0)
    box(mb, (0, 0.101, 0.06), (0.86, 0.004, 0.05), 'navy', 3, bevel=0)
    for s in (-1, 1):
        W.beam(mb, (s * 0.38, -0.08, 0.012), (s * 0.38, -0.3, 0.012), 0.05, 0.02, 'steel', 2)
        W.beam(mb, (s * 0.38, 0.08, 0.012), (s * 0.38, 0.2, 0.012), 0.05, 0.02, 'steel', 2)
    W.cylinder(mb, (0, -0.06, 0.1), (0, -0.06, 2.06), 0.012, 6, 'chrome')
    box(mb, (0, 0.0, 2.07), (0.88, 0.04, 0.03), 'chrome', bevel=0)
    PY = 0.004
    box(mb, (0, 0.0, 1.085), (0.85, 0.008, 1.95), 'white', 4, bevel=0)
    fy = PY + 0.0005
    # Kopfband gruen + Gedankenblase mit Setzling
    box(mb, (0, fy, 1.83), (0.85, 0.002, 0.46), 'green', 3, bevel=0)
    box(mb, (0, fy, 1.6), (0.85, 0.002, 0.02), 'gold', bevel=0)
    for (x, z, r) in ((0.0, 1.86, 0.16), (-0.13, 1.84, 0.1), (0.13, 1.84, 0.1), (-0.08, 1.95, 0.1), (0.08, 1.95, 0.1)):
        disc(mb, (x, fy, z), r, 9, 'white', 4, thick=0.002)
    for (x, z, r) in ((-0.2, 1.68, 0.035), (-0.25, 1.64, 0.02)):
        disc(mb, (x, fy, z), r, 6, 'white', 4, thick=0.002)
    gy = fy + 0.0025
    W.beam(mb, (0, gy, 1.78), (0, gy, 1.9), 0.012, 0.001, 'wood_dark', x_hint=(1, 0, 0))
    for sx, rz in ((-1, 0.5), (1, -0.5)):
        Ml = Matrix.Translation((sx * 0.035, gy + 0.001, 1.9)) @ Matrix.Rotation(rz, 4, 'Y')
        KK.box_m(mb, Ml, (0.07, 0.001, 0.035), 'plastic_green', bevel=0)
    box(mb, (0, gy, 1.775), (0.09, 0.001, 0.02), 'soil', bevel=0)
    # Slogan
    navy, grn = C('navy', 2), C('green', 1)
    lines = [('FÜR JEDEN', navy), ('GEFÄLLTEN BAUM', navy), ('PFLANZEN WIR', navy), ('EINEN', grn),
             ('GEDANKEN', grn)]
    z = 1.44
    for s, cell in lines:
        W.text(mb, s, (0, fy + 0.0012, z), 0.056, cell)
        z -= 0.13
    # Fussband mit kleinen Baumstuempfen
    box(mb, (0, fy, 0.3), (0.85, 0.002, 0.36), 'navy', 3, bevel=0)
    for k, x in enumerate((-0.28, -0.1, 0.08, 0.26)):
        box(mb, (x, fy + 0.0015, 0.21 + 0.01 * (k % 2)), (0.07, 0.001, 0.06 + 0.02 * (k % 2)), 'wood_light', 4,
            bevel=0)
    box(mb, (0, fy + 0.001, 0.4), (0.6, 0.001, 0.008), 'gold', bevel=0)
    return spec('pr_board', [('pr_board_body', mb, None)], view={'yaw': 150, 'elev': 12})


# ------------------------------------------------------------------ Pokal

def award_trophy():
    mb = K.MB()
    box(mb, (0, 0, 0.045), (0.24, 0.24, 0.09), 'black', bevel=0.2)
    box(mb, (0, 0, 0.115), (0.19, 0.19, 0.05), 'coal_light', bevel=0.2)
    # Plakette vorn
    box(mb, (0, 0.121, 0.052), (0.2, 0.004, 0.06), 'gold', bevel=0)
    W.text(mb, 'WALDFREUND', (0, 0.1235, 0.06), 0.0155, C('black'))
    W.text(mb, 'DES JAHRES', (0, 0.1235, 0.032), 0.0155, C('black'))
    g, gl, gd = C('gold'), C('gold_light'), C('gold_dark')
    prof = [(0, 0.14), (0.07, 0.14), (0.07, 0.155), (0.05, 0.165), (0.022, 0.18), (0.016, 0.24), (0.03, 0.255),
            (0.016, 0.27), (0.02, 0.29), (0.06, 0.31), (0.09, 0.35), (0.105, 0.41), (0.11, 0.44), (0.118, 0.45),
            (0.1, 0.452), (0.09, 0.43), (0, 0.42)]
    W.lathe(mb, (0, 0, 0), prof, 16, [gd, g, gd, g, gl, gd, gl, g, g, gl, g, gl, gl, gd, gd, gd])
    # Henkel
    for s in (-1, 1):
        pts = [(s * 0.1, 0, 0.42), (s * 0.15, 0, 0.43), (s * 0.165, 0, 0.39), (s * 0.14, 0, 0.34), (s * 0.085, 0, 0.32)]
        K.add_tube(mb, pts, [0.009] * 5, 6, lambda k, i: gl if k < 3 else g)
    # Goldbaeumchen auf dem Deckel (Zapfen auf Stumpf)
    W.cylinder(mb, (0, 0, 0.42), (0, 0, 0.47), 0.012, 8, 'gold_dark')
    W.lathe(mb, (0, 0, 0.465), [(0, 0), (0.05, 0), (0.03, 0.05), (0.04, 0.05), (0.018, 0.1), (0.026, 0.1),
                                (0, 0.15)], 8, [gd, gl, gd, gl, gd, gl])
    # Glanzkante (Lichtreflex)
    W.beam(mb, (0.06, 0.09, 0.33), (0.08, 0.075, 0.42), 0.006, 0.004, 'light', x_hint=(0, 0, 1))
    return spec('award_trophy', [('award_trophy_body', mb, None)], view={'yaw': 150, 'elev': 15})


# ------------------------------------------------------------------ Kaffeevollautomat

def coffee_machine():
    mb = K.MB()
    # Rollwagen
    for z in (0.2, 0.76):
        box(mb, (0, 0, z), (0.72, 0.52, 0.03), 'steel', 4, bevel=0.2)
        box(mb, (0, 0.262, z), (0.72, 0.006, 0.035), 'orange', bevel=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 0.34, sy * 0.24, 0.45), (0.03, 0.03, 0.66), 'steel', 2, bevel=0)
            W.cylinder(mb, (sx * 0.34, sy * 0.24, 0.08), (sx * 0.34, sy * 0.24, 0.12), 0.02, 6, 'black')
            W.cylinder(mb, (sx * 0.34 - 0.015, sy * 0.24, 0.04), (sx * 0.34 + 0.015, sy * 0.24, 0.04), 0.04, 8,
                       'rubber', cap_name='steel')
    # Unterschrank: Milchkuehler + Becherstapel
    box(mb, (-0.12, 0, 0.36), (0.3, 0.36, 0.3), 'white', 4, bevel=0.15)
    box(mb, (-0.12, 0.181, 0.42), (0.2, 0.004, 0.08), 'glass_dark', bevel=0)
    for k in range(3):
        W.cylinder(mb, (0.18 + 0.0, 0.05, 0.215 + k * 0.05), (0.18, 0.05, 0.265 + k * 0.05), 0.04, 8, 'cream', 4,
                   cap=(k == 2), r2=0.045)
    # Maschine (wuchtig)
    Z0 = 0.775
    box(mb, (0, -0.02, Z0 + 0.3), (0.46, 0.44, 0.6), 'coal_light', bevel=0.12)
    box(mb, (0, 0.2, Z0 + 0.42), (0.42, 0.006, 0.34), 'chrome', bevel=0)
    box(mb, (0, 0.205, Z0 + 0.5), (0.18, 0.004, 0.1), 'screen', bevel=0)
    for k, x in enumerate((-0.05, 0.0, 0.05)):
        box(mb, (x, 0.208, Z0 + 0.5 + (0.02 * k - 0.02)), (0.03, 0.002, 0.012), 'lcd', emit=True, bevel=0)
    for k in range(4):
        W.cylinder(mb, (-0.15 + k * 0.1, 0.203, Z0 + 0.34), (-0.15 + k * 0.1, 0.215, Z0 + 0.34), 0.016, 8,
                   'orange' if k == 0 else 'coal', cap_name='orange' if k == 0 else 'coal_light')
    # Auslauf + Tassen-Nische + Tropfschale
    box(mb, (0, 0.14, Z0 + 0.12), (0.3, 0.14, 0.16), 'coal', bevel=0)
    box(mb, (0, 0.13, Z0 + 0.235), (0.1, 0.08, 0.04), 'chrome', bevel=0.2)
    for s in (-1, 1):
        W.cylinder(mb, (s * 0.02, 0.15, Z0 + 0.215), (s * 0.02, 0.15, Z0 + 0.19), 0.008, 6, 'chrome')
    box(mb, (0, 0.18, Z0 + 0.025), (0.34, 0.12, 0.03), 'chrome', bevel=0.2)
    for k in range(5):
        box(mb, (-0.12 + k * 0.06, 0.18, Z0 + 0.041), (0.03, 0.1, 0.003), 'coal', bevel=0)
    W.lathe(mb, (0, 0.15, Z0 + 0.04), [(0, 0), (0.035, 0), (0.042, 0.08), (0.036, 0.08), (0, 0.072)], 10,
            [C('cream', 4), C('cream', 5), C('cream', 3), C('coffee')])
    # Bohnenbehaelter + Deckel
    W.lathe(mb, (0.1, -0.1, Z0 + 0.6), [(0.06, 0), (0.09, 0.14), (0.095, 0.15), (0.05, 0.17), (0, 0.17)], 10,
            [C('glass_dark'), C('coal'), C('coal_light'), C('coal_light')])
    for k in range(6):
        K.add_shape(mb, K.OCTA, (0.1 + 0.04 * math.cos(k), -0.1 + 0.04 * math.sin(k), Z0 + 0.64), (0.02, 0.02, 0.012),
                    None, lambda n: C('coffee'), smooth=False)
    # Dampflanze rechts
    W.pipe(mb, [(0.23, 0.12, Z0 + 0.3), (0.27, 0.12, Z0 + 0.3), (0.28, 0.14, Z0 + 0.2), (0.28, 0.15, Z0 + 0.1)],
           0.008, 'chrome', 4, sides=6)
    W.cylinder(mb, (0.24, 0.12, Z0 + 0.3), (0.24, 0.12, Z0 + 0.36), 0.015, 8, 'black')
    # Lueftungsschlitze seitlich
    for k in range(5):
        box(mb, (-0.231, -0.1, Z0 + 0.15 + k * 0.05), (0.004, 0.2, 0.015), 'coal', bevel=0)
    return spec('coffee_machine', [('coffee_machine_body', mb, None)],
                [('steam', (0.28, 0.15, Z0 + 0.085))], view={'yaw': 150, 'elev': 18})


# ------------------------------------------------------------------ Motivationsposter

POSTERS = {
    'a': ('WACHSTUM', [(-0.3, 0.05, 0.05), (-0.12, 0.04, 0.035), (0.05, 0.06, 0.05), (0.2, 0.035, 0.03),
                       (0.33, 0.05, 0.045)], 0.08),
    'b': ('VISION', [(-0.34, 0.04, 0.03), (-0.2, 0.05, 0.05), (0.27, 0.06, 0.06), (0.36, 0.035, 0.025)], -0.05),
    'c': ('SYNERGIE', [(-0.32, 0.045, 0.04), (-0.22, 0.045, 0.04), (-0.08, 0.05, 0.05), (0.1, 0.045, 0.04),
                       (0.24, 0.06, 0.05), (0.35, 0.04, 0.035)], 0.15),
}


def poster(key):
    title, stumps, sun_x = POSTERS[key]

    def build():
        mb = K.MB()
        # Rahmen (Rueckseite y = 0, Front +Y)
        box(mb, (0, 0.01, 0.35), (1.0, 0.02, 0.7), 'black', bevel=0)
        for z in (0.005, 0.695):
            box(mb, (0, 0.0205, z), (1.0, 0.003, 0.01), 'gold_dark', bevel=0)
        for x in (-0.495, 0.495):
            box(mb, (x, 0.0205, 0.35), (0.01, 0.003, 0.7), 'gold_dark', bevel=0)
        y = 0.0205
        X0, X1, Zb, Zt = -0.42, 0.42, 0.21, 0.645
        w = X1 - X0
        # Himmel in Baendern (oben violett -> unten gelb)
        bands = [('sunset_purple', 0.12), ('sunset_pink', 0.11), ('sunset_orange', 0.1), ('sunset_yellow', 0.055)]
        z = Zt
        for col, h in bands:
            box(mb, (0, y, z - h / 2), (w, 0.001, h), col, bevel=0)
            z -= h
        horizon = z
        half_disc(mb, (sun_x, 0, horizon), 0.09, 12, C('light'), y + 0.0012)
        half_disc(mb, (sun_x, 0, horizon), 0.115, 12, C('sunset_yellow'), y + 0.0008)
        # Boden + Baumstuempfe (Silhouetten mit heller Schnittflaeche)
        box(mb, (0, y + 0.0016, (Zb + horizon) / 2), (w, 0.001, horizon - Zb), 'soot', bevel=0)
        for sx, sw, sh in stumps:
            box(mb, (sx, y + 0.0024, horizon + sh / 2 - 0.004), (sw, 0.001, sh), 'char', bevel=0)
            box(mb, (sx, y + 0.0028, horizon + sh - 0.002), (sw * 1.05, 0.001, 0.008), 'sunset_orange', bevel=0)
            for d in (-1, 1):   # Wurzelansaetze
                Mr = Matrix.Translation((sx + d * sw * 0.55, y + 0.0024, horizon + 0.004)) @ \
                    Matrix.Rotation(d * -0.7, 4, 'Y')
                KK.box_m(mb, Mr, (sw * 0.5, 0.001, 0.012), 'char', bevel=0)
        # Titel
        W.text(mb, title, (0, y + 0.001, 0.085), 0.072, C('cream', 5))
        box(mb, (0, y + 0.0005, 0.175), (0.3, 0.001, 0.004), 'cream', 3, bevel=0)
        return spec('motivation_poster_' + key, [('poster_' + key, mb, None)],
                    view={'yaw': 165, 'elev': 8})
    build.__name__ = 'motivation_poster_' + key
    return build


# ------------------------------------------------------------------ Eroeffnungsband

SCI = Vector((0.0, 0.55, 0.62))   # Drehbolzen der Schere (liegt auf dem Kissen)


def ribbon_cutting():
    mb = K.MB()
    for s in (-1, 1):
        x = s * 0.9
        W.lathe(mb, (x, 0, 0), [(0, 0), (0.17, 0), (0.17, 0.02), (0.12, 0.035), (0.03, 0.045), (0, 0.045)], 12,
                [C('chrome'), C('steel', 4), C('chrome'), C('chrome'), C('chrome')])
        W.cylinder(mb, (x, 0, 0.04), (x, 0, 0.98), 0.025, 8, 'chrome')
        W.lathe(mb, (x, 0, 0.98), [(0, 0), (0.035, 0), (0.045, 0.04), (0.03, 0.07), (0, 0.075)], 8,
                [C('gold_dark'), C('gold'), C('gold_light'), C('gold_light')])
    # Podest mit Samtkissen fuer die Schere
    W.lathe(mb, (0, 0.55, 0), [(0, 0), (0.16, 0), (0.16, 0.02), (0.04, 0.03), (0.04, 0.55), (0.18, 0.56),
                               (0.18, 0.58), (0, 0.58)], 10,
            [C('gold_dark'), C('gold'), C('gold'), C('wood_dark'), C('gold'), C('gold_light'), C('gold')])
    box(mb, (0, 0.55, 0.6), (0.3, 0.3, 0.04), 'ribbon', bevel=0.5)
    for sx in (-1, 1):
        for sy in (-1, 1):
            K.add_shape(mb, K.OCTA, (sx * 0.15, 0.55 + sy * 0.15, 0.6), (0.012, 0.012, 0.02), None,
                        lambda n: C('gold'), smooth=False)
    # Band (eigenes Objekt), leicht durchhaengend, Schleife in der Mitte
    rb = K.MB()
    pts = [(-0.88, 0, 0.94), (-0.45, 0, 0.9), (0, 0, 0.885), (0.45, 0, 0.9), (0.88, 0, 0.94)]
    for p, q in zip(pts, pts[1:]):
        W.beam(rb, p, q, 0.004, 0.07, 'ribbon', x_hint=(0, 1, 0))
    for s in (-1, 1):
        K.add_shape(rb, K.OCTA, (s * 0.07, 0, 0.9), (0.07, 0.015, 0.04), None, lambda n: C('ribbon'), smooth=False,
                    rot=0.0, tilt=0.0)
        Mt = Matrix.Translation((s * 0.04, 0.005, 0.83)) @ Matrix.Rotation(s * 0.35, 4, 'Y')
        KK.box_m(rb, Mt, (0.035, 0.004, 0.14), 'ribbon', bevel=0)
    K.add_shape(rb, K.OCTA, (0, 0.006, 0.89), (0.025, 0.02, 0.03), None, lambda n: C('label_red'), smooth=False)
    # Riesenschere (eigenes Objekt), liegt flach auf dem Kissen, Spitzen nach +X
    sc = K.MB()
    for k, s in enumerate((-1, 1)):
        a = s * 0.12
        d = Vector((math.cos(a), math.sin(a), 0))
        nrm = Vector((-d.y, d.x, 0))
        z = SCI.z + 0.008 * (k * 2 - 1)
        tip = SCI + d * 0.42
        base = SCI - d * 0.05
        poly = [base + nrm * 0.03, SCI + d * 0.1 + nrm * 0.035, tip + nrm * 0.004, tip - nrm * 0.004,
                SCI + d * 0.1 - nrm * 0.0, base - nrm * 0.01]
        W.prism(sc, [(p.x, p.y, z - 0.004) for p in poly], (0, 0, 0.008), 'gold_light', 3)
        # Griffauge (rot) auf der Gegenseite
        hc = SCI - d * 0.16 - nrm * s * 0.03
        K.add_tube(sc, [hc + Vector((math.cos(TAU * i / 8) * 0.07, math.sin(TAU * i / 8) * 0.05, z - SCI.z))
                        for i in range(9)], [0.014] * 9, 6, lambda kk, i: C('ribbon'))
        W.beam(sc, (SCI.x, SCI.y, z), tuple(hc + d * 0.06), 0.03, 0.012, 'gold', x_hint=(0, 0, 1))
    W.cylinder(sc, SCI - Vector((0, 0, 0.016)), SCI + Vector((0, 0, 0.016)), 0.014, 8, 'gold_dark')
    return spec('ribbon_cutting', [('ribbon_cutting_body', mb, None), ('ribbon', rb, (0, 0, 0.9)),
                                   ('scissors', sc, tuple(SCI))], view={'yaw': 150, 'elev': 22})


# ------------------------------------------------------------------ Riesen-Scheck

def donation_check():
    mb = K.MB()
    # Staffelei: zwei Vorderbeine, ein Hinterbein, Ablage
    for s in (-1, 1):
        W.beam(mb, (s * 0.5, 0.18, 0.0), (s * 0.18, -0.02, 1.62), 0.05, 0.035, 'wood_light', 3, x_hint=(1, 0, 0))
    W.beam(mb, (0, -0.55, 0.0), (0, -0.06, 1.5), 0.045, 0.035, 'wood', 3, x_hint=(1, 0, 0))
    W.beam(mb, (-0.15, 0.0, 1.55), (0.15, 0.0, 1.55), 0.04, 0.04, 'wood', 3, x_hint=(0, 1, 0))
    box(mb, (0, 0.14, 0.68), (1.0, 0.1, 0.03), 'wood', 3, bevel=0)
    box(mb, (0, 0.18, 0.705), (1.0, 0.02, 0.05), 'wood_dark', 3, bevel=0)
    # Scheck: 1,5 x 0,7, leicht nach hinten gekippt, steht auf der Ablage
    tilt = math.radians(12)
    M = Matrix.Translation((0, 0.15, 0.7)) @ Matrix.Rotation(-tilt, 4, 'X')   # lokal: x quer, z hoch, +y vorn

    def B(cx, cz, sx, sz, col, base=3, dy=0.0, depth=0.002, target=mb, emit=False):
        KK.box_m(target, M, (sx, depth, sz), col, base, bevel=0, offset=(cx, dy, cz), emit=emit)

    B(0, 0.35, 1.5, 0.7, 'cream', 5, dy=-0.01, depth=0.02)
    fy = 0.0012
    B(0, 0.35, 1.44, 0.64, 'green', 6, dy=fy, depth=0.001)
    B(0, 0.62, 1.44, 0.09, 'green', 2, dy=fy + 0.0006, depth=0.001)
    W.text(mb, 'SPENDE AN DEN WALD', None, 0.052, C('cream', 6),
           M=M @ Matrix.Translation((0.02, fy + 0.0018, 0.595)))
    # Kleines Stumpf-Logo links oben
    B(0.64, 0.62, 0.05, 0.05, 'wood_light', 4, dy=fy + 0.0018, depth=0.001)
    B(0.64, 0.647, 0.055, 0.01, 'debarked_end', dy=fy + 0.0024, depth=0.001)
    # Datumslinie, Zeile "in Worten", Unterschrift, Konto-Zeichen (ohne Text)
    B(-0.45, 0.5, 0.35, 0.004, 'navy', 2, dy=fy + 0.0018, depth=0.001)
    B(0.2, 0.3, 0.9, 0.004, 'navy', 2, dy=fy + 0.0018, depth=0.001)
    B(-0.35, 0.12, 0.5, 0.004, 'navy', 2, dy=fy + 0.0018, depth=0.001)
    sig = [(-0.15, 0.15), (-0.2, 0.2), (-0.24, 0.14), (-0.29, 0.19), (-0.33, 0.13), (-0.4, 0.2), (-0.5, 0.16)]
    for p, q in zip(sig, sig[1:]):
        a = M @ Vector((p[0], fy + 0.0026, p[1]))
        b = M @ Vector((q[0], fy + 0.0026, q[1]))
        W.beam(mb, a, b, 0.006, 0.001, 'navy', 1, x_hint=M.to_3x3() @ Vector((0, 0, 1)))
    for k in range(8):
        B(0.62 - k * 0.025, 0.08, 0.012, 0.03, 'navy', 2, dy=fy + 0.0018, depth=0.001)
    # Betragsfeld (eigenes Objekt, billboard_face)
    am = K.MB()
    acx, acz = -0.38, 0.39
    B(acx, acz, 0.5, 0.13, 'navy', 2, dy=fy + 0.0018, depth=0.001)
    KK.box_m(am, M, (0.48, 0.002, 0.11), 'white', 4, bevel=0, offset=(acx, fy + 0.003, acz), emit=2)
    piv = M @ Vector((acx, fy + 0.003, acz))
    return spec('donation_check', [('donation_check_body', mb, None), ('amount_field', am, tuple(piv))],
                view={'yaw': 160, 'elev': 12})


# ------------------------------------------------------------------ Plastikbaum

def carbon_offset_tree():
    mb = K.MB()
    # Kuebel (Kunststoff, konisch) mit Erde und Deko-Kies
    W.lathe(mb, (0, 0, 0), [(0, 0), (0.17, 0), (0.22, 0.38), (0.235, 0.39), (0.235, 0.42), (0.21, 0.42),
                            (0.205, 0.39), (0, 0.39)], 4,
            [C('blech_dark'), C('blech'), C('blech_light'), C('blech_light'), C('blech'), C('blech'),
             C('concrete', 5)], phase=math.pi / 4)
    for k in range(7):
        a = TAU * k / 7
        K.add_shape(mb, K.OCTA, (math.cos(a) * 0.1, math.sin(a) * 0.1, 0.395), (0.025, 0.025, 0.01), None,
                    lambda n: C('white', 3), smooth=False)
    # Stamm (glatt, Kunststoff) + Fuss-Seam
    W.cylinder(mb, (0, 0, 0.39), (0, 0, 1.45), 0.035, 6, 'wood_light', 3, r2=0.022)
    # Krone: drei gestapelte Kegel, unrealistisch gleichmaessig
    pg, pl, pd = C('plastic_green'), C('green', 5), C('plastic_dark')
    for (z0, r, h) in ((0.75, 0.42, 0.45), (1.05, 0.33, 0.4), (1.32, 0.23, 0.38)):
        W.lathe(mb, (0, 0, z0), [(0, 0), (r, 0), (r * 0.9, 0.05), (0, h)], 10, [pd, pg, pl], phase=0.2)
    K.add_shape(mb, K.OCTA, (0, 0, 1.73), (0.03, 0.03, 0.04), None, lambda n: C('gold'), smooth=False)
    # Preisschild an einer Schnur unter dem untersten Kegel
    hang = Vector((0.3, 0.17, 0.77))
    tagc = Vector((0.3, 0.2, 0.6))
    W.beam(mb, hang, tagc + Vector((0, 0, 0.05)), 0.003, 0.003, 'paper')
    box(mb, tuple(tagc), (0.2, 0.004, 0.1), 'white', 4, bevel=0)
    box(mb, tuple(tagc + Vector((0, 0.0025, 0.043))), (0.2, 0.001, 0.014), 'label_red', bevel=0)
    W.cylinder(mb, tagc + Vector((0, -0.003, 0.043)), tagc + Vector((0, 0.004, 0.043)), 0.005, 6, 'black')
    W.text(mb, 'KOMPENSIERT', tuple(tagc + Vector((0, 0.0025, -0.018))), 0.0175, C('label_red'))
    return spec('carbon_offset_tree', [('carbon_offset_tree_body', mb, None)], view={'yaw': 145, 'elev': 15})


# ------------------------------------------------------------------ Quartalstorte

def quarterly_cake():
    mb = K.MB()
    ck, cr, ch = C('cake'), C('cream', 6), C('cake_choc')
    W.lathe(mb, (0, 0, 0), [(0, 0), (0.22, 0), (0.24, 0.012), (0.23, 0.02), (0, 0.02)], 16,
            [C('chrome'), C('chrome'), C('steel', 5), C('chrome')])
    W.lathe(mb, (0, 0, 0.02), [(0, 0), (0.17, 0), (0.17, 0.04), (0.172, 0.045), (0.172, 0.06), (0.17, 0.065),
                               (0.17, 0.1), (0, 0.1)], 16, [ck, ck, ch, ch, ch, ck, cr])
    W.lathe(mb, (0, 0, 0.12), [(0, 0), (0.105, 0), (0.105, 0.07), (0, 0.07)], 14, [ck, ck, cr])
    # Sahnetupfen
    for k in range(16):
        a = TAU * k / 16
        K.add_shape(mb, K.ico(0), (math.cos(a) * 0.15, math.sin(a) * 0.15, 0.128), (0.016, 0.016, 0.014), None,
                    lambda n: cr, smooth=True)
    for k in range(10):
        a = TAU * k / 10
        K.add_shape(mb, K.OCTA, (math.cos(a) * 0.09, math.sin(a) * 0.09, 0.193), (0.012, 0.012, 0.012), None,
                    lambda n: C('candle'), smooth=False)
    # Schokoladen-Kurve vorn auf der unteren Stufe (steigend)
    pts = [(-0.1, 0.125), (-0.05, 0.13), (0.0, 0.128), (0.04, 0.14), (0.09, 0.15)]
    for p, q in zip(pts, pts[1:]):
        W.beam(mb, (p[0], p[1], 0.121), (q[0], q[1], 0.121), 0.008, 0.002, 'cake_choc', x_hint=(0, 0, 1))
    # Kerze als Pfeil nach oben + Flamme
    W.cylinder(mb, (0, 0, 0.19), (0, 0, 0.3), 0.01, 6, 'candle')
    for k in range(3):
        box(mb, (0, 0, 0.21 + k * 0.03), (0.022, 0.022, 0.006), 'white', 5, bevel=0)
    W.prism(mb, [(-0.035, -0.008, 0.3), (0.035, -0.008, 0.3), (0, -0.008, 0.355)], (0, 0.016, 0), 'candle')
    W.cylinder(mb, (0, 0, 0.355), (0, 0, 0.365), 0.0015, 4, 'black')
    K.add_shape(mb, K.OCTA, (0, 0, 0.385), (0.01, 0.01, 0.02), None, lambda n: C('flame', emit=True), smooth=False)
    return spec('quarterly_cake', [('quarterly_cake_body', mb, None)], view={'yaw': 150, 'elev': 25})


BUILDERS = [pr_board, award_trophy, coffee_machine, poster('a'), poster('b'), poster('c'), ribbon_cutting,
            donation_check, carbon_offset_tree, quarterly_cake]

if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all(BUILDERS, DIR, 'corporate', cols=5, argv=_args)
    print('DONE')
