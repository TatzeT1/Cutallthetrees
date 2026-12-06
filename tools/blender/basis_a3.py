"""Cut All the Trees - Basis-Assets A3 (Stufen 2-4: Werkstatt, Fabrikhalle, Konzernlabor) nach den Referenzbloegen
des Users (docs/art/ref/base_s{2,3,4}_wide|detail, teleporter_s4, map_table_s4, room_door_s4, wood_chute_s3).
Eigene Arbeit, CC0, prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_a3.py -- [noexport] [only=name,name,...] [s2] [s3] [s4]
Ohne Stufenangabe werden alle Stufen gebaut und nach assets/models/base/<name>.glb exportiert (plus
assets/models/base/manifest_s2_s4.json). Raum-Vorschau (nach dem Export):
    blender -b --factory-startup --python tools/blender/basis_a3.py -- room=4   (2, 3, 4) -> docs/art/ref/base_kit_s<N>/render.png
Noch nicht im Spiel verdrahtet.

Raster und Modul-Typen EXAKT wie Stufe 1 (tools/blender/basis_a1.py), damit die Stufen austauschbar sind:
Raster 4 m, Wandhoehe 3 m, Raumseite +Y, Front +Y (Godot -Z), Bau-Palette (256er), Emission als eigene Knoten.
  base_sN_floor      Boden 4x4, Mitte = Zellmitte, Oberkante z=0, Unterkante z=-0,2.
  base_sN_wall       Wand 4 m breit, 3 m hoch, ca. 0,25 dick. Ursprung = Mitte der unteren Kante (Zellrand), Raumseite +Y.
  base_sN_wall_gate  wie Wand mit Tor-Oeffnung 2,4 x 2,4 m (Flaeche der Tuer: room_door_sN).
  base_sN_corner     Eckpfosten 0,5 x 0,5 x 3 m, Ursprung am Boden mittig. base_sN_pillar Saeule 3 m, Ursprung am Boden.
  base_sN_roof       Decken-/Dachsegment 4x4, Ursprung = Zellmitte auf Bodenhoehe, Ober-/Unterkante z=3,0..3,3.
  room_door_sN       door_l / door_r (Drehpunkt am aeusseren Rand x=-1,2/+1,2, gleitend), lock (Schloss/Preisrahmen, Code
                     blendet es beim Freischalten aus), lock_glow (emissiv). Wandursprung = Tuerursprung.
  Stufen-Zusatzmodule (nur ab S3/S4, gleicher Wandraster): base_s3_wall_glass, base_s4_wall_glass (Glasscheiben =
  eigener Knoten `glass`, transparentes Material `base_glass`).
  Deko je Stufe: S2 dome_lamp, grating, pegboard, crate; S3 highbay, railing, cabinet; S4 led_line, plant, console.
Grossobjekte: teleporter_s4 (base, ring, ring_glow, pad_glow, console_glow; Empties stand, portal), map_table_s4 (table,
  map_surface, holo, holo_shell, buttons_glow; Empty map_center), wood_chute_s3 (chute, gate, lamp_green, lamp_red;
  Empties drop_point, drop_end; Wandseite y=0).
Budget: Kit-Modul <= 300 Dreiecke, Deko <= 400, Grossobjekte <= 2500.
"""

import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
sys.path.insert(0, HERE)
import werk_common as WC  # noqa: E402

KK, K = WC.KK, WC.K
ROOT = WC.ROOT
TAU = 2 * math.pi
DIR = 'base'
H = 3.0

# Palette: A1 haengt cyan_glow/cyan_dim an BIG_SINGLES an; hier zur Laufzeit ergaenzt (nur falls noch nicht da), damit kahl_kit.py
# nicht angefasst wird (keine Merge-Konflikte). Die Zellen sind je GLB in die eigene Palettentextur eingebettet.
for _n, _h in (('cyan_glow', '4fe3e8'), ('cyan_dim', '1e8a96')):
    if _n not in [n for n, _ in KK.BIG_SINGLES]:
        KK.BIG_SINGLES.append((_n, _h))
KK.use_big_palette()
C = KK.C


# ------------------------------------------------------------------ Helfer

def bx(mb, c, s, name, base=3, emit=False):
    KK.box(mb, c, s, name, base, bevel=0, emit=emit)


def bxm(mb, M, s, name, base=3, offset=(0, 0, 0), emit=False):
    KK.box_m(mb, M, s, name, base, bevel=0, offset=offset, emit=emit)


def cyl(mb, a, b, r, sides, name, base=3, cap=True, r2=None, emit=False):
    if emit:
        a, b = Vector(a), Vector(b)
        n = (b - a).length
        cell = C(name, base, True)
        WC.lathe(mb, WC.axis_M(a, b - a), [(0, 0), (r, 0), (r if r2 is None else r2, n), (0, n)], sides,
                 [cell, cell, cell], phase=math.pi / sides)
    else:
        WC.cylinder(mb, a, b, r, sides, name, base, cap=cap, r2=r2)


def fquad(mb, pts, cell, inside):
    WC.quad(mb, pts, cell, inside)


def up_quad(mb, x0, x1, y0, y1, z, cell):
    fquad(mb, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], cell, ((x0 + x1) / 2, (y0 + y1) / 2, z - 1))


def down_quad(mb, x0, x1, y0, y1, z, cell):
    fquad(mb, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], cell, ((x0 + x1) / 2, (y0 + y1) / 2, z + 1))


def front_quad(mb, x0, x1, z0, z1, y, cell, side=1):
    """Flaeche in der XZ-Ebene bei y, sichtbar von +Y (side=1) oder -Y (side=-1)."""
    fquad(mb, [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], cell, ((x0 + x1) / 2, y - side, (z0 + z1) / 2))


def tube(mb, pts, r, sides, name, base=3, caps=False, emit=False):
    cell = C(name, base, emit)
    K.add_tube(mb, pts, [r] * len(pts), sides, lambda k, i: cell, cap_cell=cell if caps else None,
               cap_start_cell=cell if caps else None)


def glass_mat():
    m = bpy.data.materials.get('base_glass')
    if m is not None:
        return m
    m = bpy.data.materials.new('base_glass')
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (0.62, 0.86, 0.95, 1.0)
    b.inputs['Alpha'].default_value = 0.28
    b.inputs['Roughness'].default_value = 0.06
    for attr, val in (('surface_render_method', 'BLENDED'), ('blend_method', 'BLEND')):
        try:
            setattr(m, attr, val)
        except Exception:
            pass
    return m


def glass_part(name, mb):
    """Teil mit transparentem Glasmaterial (Slot 0 der Palette wird ersetzt). Fuer spec['parts'] als callable."""
    def build():
        o = KK.build(mb, name)
        o.data.materials.clear()
        o.data.materials.append(glass_mat())
        for p in o.data.polygons:
            p.material_index = 0
        return o
    return build


def spec(name, parts, budget, empties=(), extra=None):
    d = {'name': name, 'dir': DIR, 'budget': (0, budget), 'parts': parts, 'empties': list(empties)}
    if extra:
        d.update(extra)
    return d


def corr(mb, M, w, h, depth, period, cell_fn, ribs='V', splits=(0.0, 1.0), n0=0.0):
    """Wellblech-Flaeche (wie basis_a1.corr). Lokal: x = Breite (-w/2..w/2), z = Hoehe (0..h), y = Normale."""
    along, across = (h, w) if ribs == 'V' else (w, h)
    n = max(1, int(round(across / period)))
    prof = [(across * i / (2 * n), depth if i % 2 else 0.0) for i in range(2 * n + 1)]

    def P(pa, nn, pb):
        if ribs == 'V':
            return M @ Vector((pa - w / 2, n0 + nn, pb))
        return M @ Vector((pb - w / 2, n0 + nn, pa))

    for i in range(2 * n):
        (a0, n_0), (a1, n_1) = prof[i], prof[i + 1]
        slope = 1 if n_1 > n_0 else -1
        for j in range(len(splits) - 1):
            b0, b1 = splits[j] * along, splits[j + 1] * along
            idx = [mb.vert(P(a0, n_0, b0)), mb.vert(P(a1, n_1, b0)), mb.vert(P(a1, n_1, b1)), mb.vert(P(a0, n_0, b1))]
            c = sum((mb.v[k] for k in idx), Vector()) / 4
            mb.face(idx, cell_fn(i, j, slope), False, inside=c - (M.to_3x3() @ Vector((0, 1, 0))) * 1.0)


def hz_band(mb, x0, x1, z0, z1, y, n, vertical=False, side=1):
    """Gelb-schwarzes Warnband aus schraegen Flaechen (2 Dreiecke je Streifen) auf der Flaeche y (sichtbar von side)."""
    def Q(a, b, c, d, cell):
        pts = [(p[0], y, p[1]) for p in (a, b, c, d)]
        fquad(mb, pts, cell, (sum(p[0] for p in pts) / 4, y - side, sum(p[2] for p in pts) / 4))
    Q((x0, z0), (x1, z0), (x1, z1), (x0, z1), C('black'))
    if vertical:
        seg, sl = (z1 - z0) / n, (x1 - x0)
        for k in range(0, n, 2):
            za = z0 + k * seg
            zb = min(za + seg, z1)
            Q((x0, za), (x1, za + sl * 0.0 + 0.0), (x1, zb), (x0, zb), C('signal', 4))
    else:
        seg = (x1 - x0) / n
        for k in range(0, n, 2):
            xa = x0 + k * seg
            Q((xa, z0), (xa + seg, z0), (xa + seg, z1), (xa, z1), C('signal', 4))


def mat_at(x, y, z):
    return Matrix.Translation((x, y, z))


# ------------------------------------------------------------------ Stufe-4-Bausteine (weisses Konzernlabor)

W, WALL_D = 'white', 0.2


def s4_fill(mb, led, x0, x1, z0, z1):
    """Weisse Paneele (1 m breit, Fugen) in einer Rechteckflaeche der Wand; led = LED-Linie (emissiver Knoten)."""
    n = max(1, int(round((x1 - x0) / 1.0)))
    wdt = (x1 - x0) / n
    bx(mb, ((x0 + x1) / 2, 0.0, (z0 + z1) / 2), (x1 - x0, 0.12, z1 - z0), 'steel', 2)
    for k in range(n):
        xc = x0 + wdt * (k + 0.5)
        bx(mb, (xc, 0.0, (z0 + z1) / 2), (wdt - 0.05, WALL_D, z1 - z0 - 0.04), W, 3 + (k % 2) * 0)


def build_s4_floor():
    mb, led = K.MB(), K.MB()
    bx(mb, (0, 0, -0.1), (4.0, 4.0, 0.2), 'coal', 2)
    for i, (xc, yc) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        bx(mb, (xc, yc, -0.1), (1.96, 1.96, 0.2), 'coal_light', 2 if i % 3 == 0 else 1)
    # Spiegelglanz-Andeutung: hellere Streifen
    for p0, p1 in (((-1.5, -1.5), (-0.6, -0.6)), ((0.5, 0.4), (1.4, 1.3))):
        fquad(mb, [(p0[0], p0[1] + 0.12, 0.004), (p0[0] + 0.12, p0[1], 0.004), (p1[0], p1[1] - 0.12, 0.004),
                   (p1[0] - 0.12, p1[1], 0.004)], C('steel', 3), (0, 0, -1))
    cy = C('cyan_glow', emit=True)
    up_quad(led, -2, 2, -2.0, -1.94, 0.006, cy)    # Randlinien (halbe Breite, Nachbarmodule ergaenzen zur vollen)
    up_quad(led, -2, 2, 1.94, 2.0, 0.006, cy)
    up_quad(led, -2.0, -1.94, -1.94, 1.94, 0.006, cy)
    up_quad(led, 1.94, 2.0, -1.94, 1.94, 0.006, cy)
    up_quad(led, -2, 2, -0.02, 0.02, 0.006, C('cyan_dim', emit=True))
    return spec('base_s4_floor', [('base_s4_floor', mb, None, None), ('led', led, None, None)], 300)


def s4_wall_frame(mb, led, x0=-2.0, x1=2.0, z_top=2.65):
    bx(mb, (0, 0, 0.15), (4.0, 0.26, 0.3), 'navy', 2)
    bx(mb, (0, 0, 2.8), (4.0, 0.26, 0.3), W, 3)
    bx(mb, (0, 0, 2.975), (4.0, 0.28, 0.05), 'chrome', 3)
    cy = C('cyan_glow', emit=True)
    for side in (1, -1):
        front_quad(led, -1.95, 1.95, 0.32, 0.36, side * 0.131, cy, side)
        front_quad(led, -1.95, 1.95, 2.62, 2.66, side * 0.131, C('light', emit=True), side)


def build_s4_wall():
    mb, led = K.MB(), K.MB()
    s4_fill(mb, led, -2.0, 2.0, 0.3, 2.65)
    s4_wall_frame(mb, led)
    return spec('base_s4_wall', [('base_s4_wall', mb, None, None), ('led', led, None, None)], 300)


def build_s4_wall_glass():
    mb, led, gl = K.MB(), K.MB(), K.MB()
    bx(mb, (0, 0, 0.15), (4.0, 0.26, 0.3), 'navy', 2)
    bx(mb, (0, 0, 2.8), (4.0, 0.26, 0.3), W, 3)
    bx(mb, (0, 0, 2.975), (4.0, 0.28, 0.05), 'chrome', 3)
    for x in (-1.95, 0.0, 1.95):
        bx(mb, (x, 0, 1.45), (0.1 if abs(x) > 1 else 0.14, 0.2, 2.3), W, 4)
    for xc in (-0.975, 0.975):
        bx(gl, (xc, 0.0, 1.45), (1.8, 0.04, 2.3), 'glass')
    cy = C('cyan_glow', emit=True)
    for side in (1, -1):
        front_quad(led, -1.9, 1.9, 0.32, 0.35, side * 0.131, cy, side)
        front_quad(led, -1.9, 1.9, 2.62, 2.65, side * 0.131, C('light', emit=True), side)
    return spec('base_s4_wall_glass', [('base_s4_wall_glass', mb, None, None), ('glass', glass_part('glass', gl), None, None),
                                        ('led', led, None, None)], 300)


def build_s4_gate():
    mb, led = K.MB(), K.MB()
    ow, oh = 2.4, 2.4
    for s in (-1, 1):
        s4_fill(mb, led, *sorted((s * 1.34, s * 2.0)), 0.3, 2.65)
        bx(mb, (s * 1.27, 0, 1.2), (0.14, 0.3, 2.4), W, 4)
        bx(mb, (s * 1.6, 0, 0.15), (0.8, 0.26, 0.3), 'navy', 2)
    bx(mb, (0, 0, 2.5), (ow + 0.28, 0.3, 0.2), W, 4)
    bx(mb, (0, 0, 2.7), (ow + 0.28, 0.2, 0.2), 'steel', 3)
    bx(mb, (0, 0, 2.88), (4.0, 0.26, 0.24), W, 3)
    bx(mb, (0, 0, 2.995), (4.0, 0.28, 0.05), 'chrome', 3)
    bx(mb, (0, 0, 0.02), (ow, 0.3, 0.04), 'steel', 2)
    cy = C('cyan_glow', emit=True)
    for side in (1, -1):
        y = side * 0.151
        front_quad(led, -1.34, -1.30, 0.02, 2.4, y, cy, side)
        front_quad(led, 1.30, 1.34, 0.02, 2.4, y, cy, side)
        front_quad(led, -1.34, 1.34, 2.38, 2.42, y, cy, side)
        front_quad(led, -1.9, 1.9, 2.62, 2.65, side * 0.131, C('light', emit=True), side)
    # Statusleuchte ueber dem Tor (Raumseite)
    bx(mb, (0, 0.18, 2.58), (0.34, 0.1, 0.1), 'navy', 2)
    bx(led, (0, 0.235, 2.58), (0.26, 0.02, 0.05), 'cyan_glow', emit=True)
    for sg in (-1, 1):       # orange Fuesse an den Pfosten, Navy-Ecken oben an der Oeffnung (wie Referenzblatt)
        bx(mb, (sg * 1.27, 0, 0.06), (0.32, 0.36, 0.12), 'orange', 3)
        bx(mb, (sg * 1.27, 0, 2.38), (0.2, 0.32, 0.2), 'navy', 3)
    return spec('base_s4_wall_gate', [('base_s4_wall_gate', mb, None, None), ('led', led, None, None)], 300)


def build_s4_corner():
    mb, led = K.MB(), K.MB()
    bx(mb, (0, 0, 0.12), (0.7, 0.7, 0.24), 'navy', 2)
    bx(mb, (0, 0, 1.62), (0.5, 0.5, 2.76), W, 3)
    bx(mb, (0, 0, 2.9), (0.56, 0.56, 0.2), W, 4)
    bx(mb, (0, 0, 0.62), (0.54, 0.54, 0.05), 'chrome', 3)
    bx(mb, (0, 0, 2.62), (0.54, 0.54, 0.05), 'chrome', 3)
    for dx, dy in ((0.252, 0.0), (-0.252, 0.0), (0.0, 0.252), (0.0, -0.252)):
        sx, sy = (0.0, 0.06) if dx else (0.06, 0.0)
        cell = C('cyan_glow', emit=True)
        if dx:
            fquad(led, [(dx, -0.03, 0.9), (dx, 0.03, 0.9), (dx, 0.03, 2.3), (dx, -0.03, 2.3)], cell, (0, 0, 1.6))
        else:
            fquad(led, [(-0.03, dy, 0.9), (0.03, dy, 0.9), (0.03, dy, 2.3), (-0.03, dy, 2.3)], cell, (0, 0, 1.6))
    return spec('base_s4_corner', [('base_s4_corner', mb, None, None), ('led', led, None, None)], 300)


def build_s4_pillar():
    mb, led = K.MB(), K.MB()
    WC.lathe(mb, (0, 0, 0), [(0, 0), (0.32, 0), (0.32, 0.14), (0.2, 0.2), (0.2, 2.78), (0.32, 2.84), (0.32, 3.0), (0, 3.0)], 8,
             [C('navy', 2), C('navy', 3), C('navy', 4), C('white', 3), C('chrome', 3), C('chrome', 4), C('chrome', 5)],
             phase=math.pi / 8)
    for z in (0.9, 1.0, 2.2):
        WC.lathe(led, (0, 0, z), [(0.207, 0), (0.207, 0.035)], 8, [C('cyan_glow', emit=True)], phase=math.pi / 8)
    return spec('base_s4_pillar', [('base_s4_pillar', mb, None, None), ('led', led, None, None)], 300)


def build_s4_roof():
    mb, led = K.MB(), K.MB()
    bx(mb, (0, 0, 3.15), (4.0, 4.0, 0.3), W, 3)
    for s in (-1, 1):
        bx(mb, (s * 1.95, 0, 3.0), (0.1, 3.9, 0.04), 'chrome', 3)
        bx(mb, (0, s * 1.95, 3.0), (3.9, 0.1, 0.04), 'chrome', 3)
    cy = C('light', emit=True)
    down_quad(led, -1.6, 1.6, -0.14, 0.14, 2.994, cy)
    down_quad(led, -0.14, 0.14, -1.6, -0.14, 2.994, cy)
    down_quad(led, -0.14, 0.14, 0.14, 1.6, 2.994, cy)
    return spec('base_s4_roof', [('base_s4_roof', mb, None, None), ('led', led, None, None)], 300)


def door_common(parts, leaf_fn, lock_fn):
    for name, s in (('door_l', -1), ('door_r', 1)):
        mb = K.MB()
        leaf_fn(mb, s, s * (0.015 + 1.17 / 2), 1.17, 0.07, 2.33)
        parts.append((name, mb, (s * 1.2, 0.0, 0.0), None))
    lock, glow = lock_fn()
    parts.append(('lock', lock, None, None))
    parts.append(('lock_glow', glow, None, None))


def build_s4_door():
    def leaf(mb, s, cx, w, z0, hh):
        bx(mb, (cx, 0.0, z0 + hh / 2), (w, 0.06, hh - 0.1), 'ice', 5)         # Milchglas
        bx(mb, (cx, 0.0, z0 + 0.02), (w, 0.1, 0.1), W, 3)
        bx(mb, (cx, 0.0, z0 + hh - 0.03), (w, 0.1, 0.08), W, 3)
        bx(mb, (s * (0.015 + w), 0.0, z0 + hh / 2), (0.08, 0.1, hh), W, 4)
        bx(mb, (s * 0.04, 0.0, z0 + hh / 2), (0.05, 0.1, hh), W, 3)
        for z in (z0 + 0.55, z0 + 1.2, z0 + 1.85):     # Milchglas-Rippen
            bx(mb, (cx, 0.035, z), (w - 0.2, 0.012, 0.03), 'glass', 3)
        bx(mb, (s * 0.075, 0.0, z0 + hh / 2), (0.014, 0.12, hh - 0.3), 'cyan_glow', emit=True)   # LED an der Schliesskante

    def lock():
        m, g = K.MB(), K.MB()
        bx(m, (1.52, 0.17, 1.2), (0.26, 0.06, 0.44), W, 4)             # Zugangspanel (Wand rechts neben der Tuer)
        bx(m, (1.52, 0.205, 1.2), (0.2, 0.012, 0.36), 'navy', 2)
        bx(m, (0.0, 0.17, 2.18), (0.76, 0.05, 0.32), 'orange', 3)      # leerer Rahmen fuer die Preisanzeige (kein Text)
        bx(m, (0.0, 0.197, 2.18), (0.66, 0.012, 0.22), 'navy', 2)
        cyl(g, (1.52, 0.21, 1.25), (1.52, 0.235, 1.25), 0.065, 8, 'cyan_glow', emit=True)
        return m, g
    parts = []
    door_common(parts, leaf, lock)
    return spec('room_door_s4', parts, 300, [('price_anchor', (0.0, 0.2, 2.18))])


# ------------------------------------------------------------------ Stufe-4-Deko

def build_s4_led_line():
    mb, glow = K.MB(), K.MB()
    bx(mb, (0, 0, 0.04), (1.5, 0.18, 0.08), W, 3)
    bx(mb, (0, 0, 0.1), (1.54, 0.1, 0.03), 'chrome', 3)
    for s in (-1, 1):
        tube(mb, [Vector((s * 0.6, 0, 0.1)), Vector((s * 0.6, 0, 0.6))], 0.012, 4, 'chrome', 3)
    bx(glow, (0, 0, -0.005), (1.42, 0.12, 0.012), 'light', emit=True)
    bx(glow, (0, 0, -0.012), (1.42, 0.02, 0.006), 'cyan_glow', emit=True)
    return spec('base_s4_led_line', [('housing', mb, None, None), ('led', glow, None, None)], 400)


def build_s4_plant():
    mb = K.MB()
    WC.lathe(mb, (0, 0, 0), [(0, 0), (0.2, 0), (0.28, 0.42), (0.3, 0.45), (0.26, 0.45), (0.0, 0.4)], 6,
             [C('white', 2), C('white', 3), C('white', 4), C('white', 5), C('soil_dark')], phase=math.pi / 6)
    rng = random.Random(8)
    for k in range(9):
        a = TAU * k / 9 + rng.uniform(-0.2, 0.2)
        lean = rng.uniform(0.35, 0.8)
        ln = rng.uniform(0.5, 0.78)
        base = Vector((0.04 * math.cos(a), 0.04 * math.sin(a), 0.43))
        tip = base + Vector((math.cos(a) * lean * ln * 0.8, math.sin(a) * lean * ln * 0.8, ln * 0.85))
        mid = base.lerp(tip, 0.5) + Vector((math.cos(a), math.sin(a), 0)) * 0.05
        nrm = Vector((-math.sin(a), math.cos(a), 0)) * 0.1
        pts = [base, mid + nrm, tip, mid - nrm]
        c = (base + tip) / 2
        mb.face([mb.vert(p) for p in pts], C('plastic_green', 3 + k % 3), False, inside=c - Vector((0, 0, 0.5)))
        mb.face([mb.vert(p) for p in reversed(pts)], C('plastic_dark', 3), False, inside=c + Vector((0, 0, 0.5)))
    return spec('base_s4_plant', [('base_s4_plant', mb, None, None)], 400)


def build_s4_console():
    mb, glow = K.MB(), K.MB()
    bx(mb, (0, 0, 0.06), (0.52, 0.42, 0.12), 'navy', 2)
    bx(mb, (0, 0, 0.5), (0.4, 0.3, 0.76), W, 3)
    # geneigtes Bedienfeld
    Mt = K.frame_matrix((0, 0.0, 0.92), Vector((0, math.cos(math.radians(30)), math.sin(math.radians(30)))))
    bxm(mb, Mt, (0.4, 0.34, 0.07), 'steel', 3)
    for i, nm in enumerate(('cyan_glow', 'orange', 'cyan_glow')):
        p = Mt @ Vector((-0.12 + i * 0.12, 0.02, 0.045))
        n = Mt.to_3x3() @ Vector((0, 0, 1))
        if nm == 'orange':
            cyl(mb, p, p + n * 0.025, 0.04, 8, 'orange', 3)
        else:
            cyl(glow, p, p + n * 0.025, 0.04, 8, 'cyan_glow', emit=True)
    bx(mb, (0, 0.152, 0.35), (0.3, 0.012, 0.1), 'coal', 2)
    return spec('base_s4_console', [('base_s4_console', mb, None, None), ('led', glow, None, None)], 400)


# ------------------------------------------------------------------ Stufe-4-Grossobjekte

def ring_pt(cy, cz, R, a):
    return Vector((R * math.sin(a), cy, cz + R * math.cos(a)))


def build_s4_teleporter():
    base, ring, rg, pg, cg = K.MB(), K.MB(), K.MB(), K.MB(), K.MB()
    N = 24
    # Sockel: dunkler Unterbau, cremefarbene Platte, zwei braune Stufen (Referenz: Turnaround-Blatt)
    prof = [(0, 0), (2.3, 0), (2.3, 0.14), (2.0, 0.14), (2.0, 0.28), (1.7, 0.28), (1.7, 0.42), (0, 0.42)]
    WC.lathe(base, (0, 0, 0), prof, N, [C('navy', 1), C('navy', 3), C('wood', 4), C('wood', 2), C('wood', 5),
                                        C('wood', 2), C('cream', 4)])
    WC.lathe(base, (0, 0, 0.065), [(2.305, 0), (2.305, 0.03)], N, [C('orange', 3)])
    WC.lathe(base, (0, 0, 0.421), [(1.45, 0), (1.42, 0)], N, [C('orange', 3)])
    # Konsole rechts davon: cremefarben, dunkler Fuss, Bedienfeld mit drei Knoepfen
    bx(base, (2.75, 0.4, 0.07), (0.62, 0.46, 0.14), 'navy', 3)
    bx(base, (2.75, 0.4, 0.55), (0.42, 0.3, 0.82), 'cream', 3)
    Mt = K.frame_matrix((2.75, 0.4, 1.0), Vector((0, math.cos(math.radians(30)), math.sin(math.radians(30)))))
    bxm(base, Mt, (0.42, 0.36, 0.07), 'navy', 3)
    for i in range(3):
        p = Mt @ Vector((0.0, -0.1 + i * 0.1, 0.045))
        n = Mt.to_3x3() @ Vector((0, 0, 1))
        (cyl(base, p, p + n * 0.025, 0.04, 8, 'orange', 3) if i == 1 else cyl(cg, p, p + n * 0.025, 0.04, 8, 'cyan_glow', emit=True))
    # Ring: dicker cremefarbener Reif mit Fasen, Achse Y; Fuesse aus Navy-Bloecken links/rechts
    cy, cz = -0.9, 1.5
    M = WC.axis_M((0, cy, cz), (0, 1, 0))
    prof = [(0.82, -0.26), (1.2, -0.26), (1.36, -0.12), (1.36, 0.12), (1.2, 0.26), (0.82, 0.26), (0.82, -0.26)]
    WC.lathe(ring, M, prof, 24, [C('cream', 3), C('cream', 4), C('cream', 3), C('cream', 4), C('navy', 3), C('cream', 2)])
    WC.lathe(ring, M, [(1.1, 0.262), (1.04, 0.262)], 24, [C('orange', 3)])
    WC.lathe(ring, M, [(1.04, -0.262), (1.1, -0.262)], 24, [C('orange', 3)])
    for s in (-1, 1):
        bx(base, (s * 1.0, cy, 0.62), (0.56, 0.62, 0.4), 'navy', 3)
        bx(base, (s * 1.0, cy + 0.32, 0.5), (0.5, 0.02, 0.06), 'orange', 3)
    # leuchtender Innenrand (innen und vorn/hinten)
    WC.lathe(rg, M, [(0.812, 0.2), (0.812, -0.2)], 24, [C('cyan_glow', emit=True)])
    WC.lathe(rg, M, [(0.9, 0.266), (0.84, 0.266)], 24, [C('cyan_glow', emit=True)])
    WC.lathe(rg, M, [(0.84, -0.266), (0.9, -0.266)], 24, [C('cyan_glow', emit=True)])
    n = 24
    for k in range(n):    # leuchtender Kreis auf dem Podest
        a0, a1 = TAU * k / n, TAU * (k + 1) / n
        p = [(0.85 * math.cos(a0), 0.85 * math.sin(a0), 0.426), (0.85 * math.cos(a1), 0.85 * math.sin(a1), 0.426),
             (1.0 * math.cos(a1), 1.0 * math.sin(a1), 0.426), (1.0 * math.cos(a0), 1.0 * math.sin(a0), 0.426)]
        fquad(pg, p, C('cyan_glow', emit=True), (0, 0, 0))
    piv = (0.0, cy, cz)
    return spec('teleporter_s4', [('base', base, None, None), ('ring', ring, piv, None), ('ring_glow', rg, piv, None),
                                   ('pad_glow', pg, None, None), ('console_glow', cg, None, None)], 2500,
                [('stand', (0, 0.3, 0.43)), ('portal', (0, cy, cz))])


def holo_terrain():
    """Hologramm-Insel: Hoehenraster (Wiese, Fels, Schnee; unbeleuchtet-neutral) + Fluss und Sockelplatte (emissiv, eigener Knoten)."""
    land, wat = K.MB(), K.MB()
    nx, ny = 15, 9
    wd, ht = 1.5, 0.84
    z0 = 0.99

    def hgt(x, y):
        edge = max(0.0, 1.0 - max(abs(x) / (wd / 2), abs(y) / (ht / 2)) ** 3)          # Inselrand faellt ab
        m = max(0.0, 0.55 - math.hypot((x - 0.4) / 0.8, (y + 0.05) / 0.7)) * 0.9      # Berg
        m2 = max(0.0, 0.3 - math.hypot((x + 0.45) / 0.5, (y - 0.15) / 0.4)) * 0.5
        r = 0.05 + 0.05 * math.sin(x * 3.1) * math.cos(y * 2.3) + 0.03 * math.sin(x * 7 + y * 3)
        river = abs(y - (0.12 * math.sin(x * 3.4 + 0.5) + 0.06)) < 0.07
        return ((0.0 if river else max(0.02, r + m + m2)) * min(1.0, edge * 2.2)), river

    grid = [[None] * nx for _ in range(ny)]
    isw = [[False] * nx for _ in range(ny)]
    for j in range(ny):
        for i in range(nx):
            x = -wd / 2 + wd * i / (nx - 1)
            y = -ht / 2 + ht * j / (ny - 1)
            h, w = hgt(x, y)
            grid[j][i] = Vector((x, y, z0 + h))
            isw[j][i] = w
    ids = {}

    def vid(mb, a, b):
        k = (id(mb), a, b)
        if k not in ids:
            ids[k] = mb.vert(grid[a][b])
        return ids[k]
    for j in range(ny - 1):
        for i in range(nx - 1):
            q = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
            for tri in ([q[0], q[1], q[2]], [q[0], q[2], q[3]]):
                hh = sum(grid[a][b].z for a, b in tri) / 3 - z0
                w = any(isw[a][b] for a, b in tri) and hh < 0.03
                if w:
                    mb, cell = wat, C('cyan_glow', emit=True)
                else:
                    mb = land
                    cell = (C('leaf', 3) if hh < 0.1 else C('green', 3) if hh < 0.2 else C('copper', 3) if hh < 0.3
                            else C('steel', 4) if hh < 0.4 else C('white', 4))
                pts = [grid[a][b] for a, b in tri]
                mb.face([vid(mb, a, b) for a, b in tri], cell, False, inside=sum(pts, Vector()) / 3 - Vector((0, 0, 1)))
    rng = random.Random(4)
    placed = 0
    while placed < 36:
        x = rng.uniform(-wd / 2 + 0.07, wd / 2 - 0.07)
        y = rng.uniform(-ht / 2 + 0.07, ht / 2 - 0.07)
        h, w = hgt(x, y)
        if w or h > 0.22 or h < 0.03:
            continue
        placed += 1
        WC.lathe(land, (x, y, z0 + h), [(0.035, 0), (0.0, 0.12)], 4, [C('green', 2 + placed % 3)], phase=0.4)
    # leuchtende Sockelplatte der Insel
    up_quad(wat, -wd / 2 - 0.03, wd / 2 + 0.03, -ht / 2 - 0.03, ht / 2 + 0.03, z0 - 0.012, C('cyan_dim', emit=True))
    return land, wat


def build_s4_map_table():
    mb, led, btn = K.MB(), K.MB(), K.MB()
    top_z = 0.92
    # Unterbau: dunkler Trapez-Block mit orangen Fuessen, cremefarbene Platte mit Fasen, dunkle Glasplatte
    bx(mb, (0, 0, 0.4), (1.4, 0.7, 0.56), 'navy', 3)
    bx(mb, (0, 0, 0.14), (1.64, 0.82, 0.2), 'navy', 2)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, (sx * 0.72, sy * 0.34, 0.05), (0.24, 0.2, 0.1), 'orange', 3)
    KK.box(mb, (0, 0, 0.8), (1.9, 1.08, 0.24), 'cream', 4, bevel=0.45)
    bx(mb, (0, 0, top_z - 0.02), (1.7, 0.88, 0.04), 'navy', 2)
    bx(mb, (0, 0, top_z - 0.005), (1.58, 0.76, 0.012), 'coal', 2)
    cy = C('cyan_glow', emit=True)
    for sx in (-1, 1):
        up_quad(led, sx * 0.8 - 0.02, sx * 0.8 + 0.02, -0.36, 0.36, top_z + 0.002, cy)
    for sy in (-1, 1):
        up_quad(led, -0.8, 0.8, sy * 0.36 - 0.02, sy * 0.36 + 0.02, top_z + 0.002, cy)
    # zwei Bedienfelder an den Schmalseiten
    for sx in (-1, 1):
        Mt = K.frame_matrix((sx * 0.98, 0.0, 0.84), Vector((sx * math.cos(math.radians(28)), 0, math.sin(math.radians(28)))))
        bxm(mb, Mt, (0.3, 0.22, 0.05), 'navy', 3)
        for i in range(2):
            p = Mt @ Vector((-0.07 + i * 0.14, 0.0, 0.035))
            n = Mt.to_3x3() @ Vector((0, 0, 1))
            cyl(btn, p, p + n * 0.02, 0.03, 8, 'cyan_glow' if i else 'orange', emit=True)
    land, wat = holo_terrain()
    shell = K.MB()
    bx(shell, (0, 0, 0.99 + 0.14), (1.56, 0.9, 0.02), 'glass')      # duenne Hologramm-Deckscheibe
    bx(shell, (0, 0, 0.99 + 0.005), (1.56, 0.9, 0.012), 'glass')

    def map_surface():
        import numpy as np
        W_, H_ = 96, 64
        img = np.zeros((H_, W_, 3), dtype=np.float32)
        img[:] = (0.06, 0.12, 0.16)
        for x in range(0, W_, 8):
            img[:, x] = (0.1, 0.45, 0.5)
        for y in range(0, H_, 8):
            img[y, :] = (0.1, 0.45, 0.5)
        img[:2, :] = img[-2:, :] = img[:, :2] = img[:, -2:] = (0.3, 0.85, 0.9)
        px = np.ones((H_, W_, 4), dtype=np.float32)
        px[..., :3] = img
        im = bpy.data.images.new('map_paper', W_, H_, alpha=False)
        im.pixels[:] = px.ravel()
        im.pack()
        mat = K.make_material('map_paper', im)
        hw, hd, z = 0.74, 0.37, top_z + 0.0055
        me = bpy.data.meshes.new('map_surface')
        me.from_pydata([(-hw, -hd, z), (hw, -hd, z), (hw, hd, z), (-hw, hd, z)], [], [(0, 1, 2, 3)])
        uv = me.uv_layers.new(name='UVMap')
        for li, (u, v) in zip(me.polygons[0].loop_indices, ((0, 0), (1, 0), (1, 1), (0, 1))):
            uv.data[li].uv = (u, v)
        me.materials.append(mat)
        me.validate(clean_customdata=False)
        me.update()
        ob = bpy.data.objects.new('map_surface', me)
        bpy.context.scene.collection.objects.link(ob)
        return ob
    return spec('map_table_s4', [('table', mb, None, None), ('map_surface', map_surface, None, None),
                                  ('holo', land, None, None), ('holo_glow', wat, None, None),
                                  ('holo_shell', glass_part('holo_shell', shell), None, None),
                                  ('led', led, None, None), ('buttons_glow', btn, None, None)], 2500,
                [('map_center', (0, 0, top_z + 0.01))])


def build_s3_chute():
    mb, gate, lg, lr = K.MB(), K.MB(), K.MB(), K.MB()
    cx, cz = 0.0, 2.0
    R = 0.5
    # Wandrahmen aus Holzbohlen mit Navy-Montageplatte (an der Wand, y 0..0.14)
    for s in (-1, 1):
        bx(mb, (s * 1.12, 0.07, 1.65), (0.26, 0.14, 2.7), 'wood', 3)
    for z in (0.37, 2.93):
        bx(mb, (0, 0.07, z), (2.5, 0.14, 0.26), 'wood', 4)
    bx(mb, (0, 0.1, 1.65), (1.98, 0.08, 2.44), 'wood_dark', 3)
    bx(mb, (0, 0.15, cz - 0.1), (1.5, 0.06, 1.5), 'werk_navy', 3)
    for sx in (-1, 1):
        for sz in (-1, 1):
            bx(mb, (sx * 0.62, 0.19, cz - 0.1 + sz * 0.62), (0.1, 0.04, 0.1), 'steel', 3)
    # polierter Stahlkruemmer: aus der Wand nach vorn, dann nach unten in den Trichter
    pts = [Vector((cx, 0.12, cz)), Vector((cx, 0.55, cz)), Vector((cx, 0.95, cz - 0.1)), Vector((cx, 1.25, cz - 0.38)),
           Vector((cx, 1.42, cz - 0.75))]
    K.add_tube(mb, pts, [R, R, R, R, R], 10, lambda k, i: C('stainless', 5 if k % 2 else 3), cap_cell=C('black'))
    for t in (0.5, 0.95):
        pp = pts[0].lerp(pts[1], t) if t < 0.9 else pts[2]
        cyl(mb, pp - Vector((0, 0.05, 0)), pp + Vector((0, 0.05, 0)), R + 0.06, 10, 'werk_navy', 3)
    # Klappe (gate) mit Warnband am Knickpunkt; Drehpunkt = Scharnier oben am Kruemmer
    hy, hz = 0.95, cz - 0.1 + R
    flap = K.MB()
    bx(flap, (0, 0.0, 0.0), (0.96, 0.5, 0.14), 'werk_navy', 3)
    hz_band(flap, -0.45, 0.45, -0.05, 0.05, -0.251, 8, False, -1)
    hz_band(flap, -0.45, 0.45, -0.05, 0.05, 0.251, 8, False, 1)
    flap.v = [v + Vector((0, hy + 0.12, hz + 0.1)) for v in flap.v]
    gate.extend(flap)
    # Hydraulikzylinder links/rechts (Rohr + Kolbenstange) und Hopper (Stahlbleche)
    for s in (-1, 1):
        a, b = Vector((s * 0.6, 0.7, cz + 0.45)), Vector((s * 0.6, 1.3, cz - 0.55))
        tube(mb, [a, a.lerp(b, 0.55)], 0.05, 5, 'werk_navy', 3)
        tube(mb, [a.lerp(b, 0.55), b], 0.025, 5, 'chrome', 3)
        bx(mb, a, (0.1, 0.12, 0.1), 'steel', 3)
        bx(mb, b, (0.1, 0.12, 0.1), 'steel', 3)
        WC.beam(mb, Vector((s * 0.56, 1.0, 1.05)), Vector((s * 0.38, 2.4, 0.95)), 0.05, 0.6, 'stainless', 3, x_hint=(0, 0, 1))
    bx(mb, (0, 1.55, 1.2), (0.9, 0.06, 0.5), 'stainless', 2)
    WC.beam(mb, Vector((0, 1.3, 1.45)), Vector((0, 2.4, 0.98)), 0.9, 0.04, 'stainless', 4)
    # Band: gruene Rahmen, dunkles Band, Holzbeine, Rollen
    by0, by1, bz = 2.4, 4.3, 0.95
    for s in (-1, 1):
        bx(mb, (s * 0.56, (by0 + by1) / 2, bz - 0.05), (0.12, by1 - by0, 0.22), 'werk_green', 3)
        bx(mb, (s * 0.56, (by0 + by1) / 2, bz + 0.09), (0.05, by1 - by0, 0.08), 'werk_green', 4)
        for y in (by0 + 0.2, (by0 + by1) / 2, by1 - 0.2):
            bx(mb, (s * 0.56, y, bz / 2 - 0.1), (0.12, 0.14, bz - 0.2), 'wood', 3)
    bx(mb, (0, (by0 + by1) / 2, bz - 0.02), (1.0, by1 - by0, 0.06), 'werk_navy', 3)
    for k in range(5):
        bx(mb, (0, by0 + 0.2 + k * 0.38, bz + 0.012), (0.96, 0.05, 0.012), 'coal_light', 3)
    for y in (by0 - 0.02, by1 + 0.02):
        cyl(mb, (-0.54, y, bz - 0.04), (0.54, y, bz - 0.04), 0.1, 8, 'roller', 3)
    # Steuerkasten (cremefarben, Display ohne Text) und Signalleuchte (gruen ueber rot)
    bx(mb, (1.28, 0.3, 1.5), (0.32, 0.3, 0.4), 'cream', 3)
    bx(mb, (1.28, 0.46, 1.52), (0.2, 0.02, 0.14), 'coal', 2)
    bx(mb, (1.28, 0.46, 1.36), (0.18, 0.02, 0.04), 'orange', 3)
    cyl(mb, (1.1, 0.3, 0.0), (1.1, 0.3, 2.45), 0.04, 6, 'black', 3)
    cyl(lr, (1.1, 0.3, 2.45), (1.1, 0.3, 2.62), 0.1, 8, 'red', emit=True)
    cyl(lg, (1.1, 0.3, 2.66), (1.1, 0.3, 2.83), 0.1, 8, 'plastic_green', emit=True)
    cyl(mb, (1.1, 0.3, 2.62), (1.1, 0.3, 2.66), 0.07, 8, 'black')
    piv = (0.0, hy + 0.12, hz + 0.1)
    return spec('wood_chute_s3', [('chute', mb, None, None), ('gate', gate, piv, None), ('lamp_green', lg, None, None),
                                   ('lamp_red', lr, None, None)], 2500,
                [('drop_point', (cx, 1.3, cz - 0.4)), ('drop_end', (0.0, by1 - 0.1, bz + 0.05)), ('gate_hinge', piv)])


# ------------------------------------------------------------------ Stufe 2 "Werkstatt" (geflickt, Industrielampen, Gitterroste)

PATCH = (('rust', 3), ('werk_green', 3), ('cream', 3), ('werk_orange', 3), ('werk_green', 4), ('blech_light', 3),
         ('rust', 4), ('cream', 4))


def s2_fill(mb, rng, x0, x1, z0, z1, off=0):
    """Wellblech-Flicken in verschiedenen Farben (ca. 1 m breit); dunkle Rueckplatte."""
    n = max(1, int(round((x1 - x0) / 1.0)))
    wdt = (x1 - x0) / n
    for k in range(n):
        fam, sh = PATCH[(rng.randrange(len(PATCH)) + k + off) % len(PATCH)]
        xa = x0 + wdt * k
        corr(mb, Matrix.Translation((xa + wdt / 2, 0.0, z0)), wdt - 0.03, z1 - z0, 0.08, 0.5,
             lambda i, j, slope, fam=fam, sh=sh: C(fam, sh + (1 if slope > 0 else -1)), 'V', (0.0, 1.0))
    fquad(mb, [(x0, -0.1, z0), (x0, -0.1, z1), (x1, -0.1, z1), (x1, -0.1, z0)], C('blech_dark'), ((x0 + x1) / 2, 0.6, (z0 + z1) / 2))


def build_s2_floor():
    mb = K.MB()
    bx(mb, (0, 0, -0.1), (4.0, 4.0, 0.2), 'concrete', 4)
    sy, bk = C('road_yellow'), C('black')
    for k in range(8):       # Warnstreifen-Band am Zellrand (halbe Breite, Nachbarn ergaenzen)
        x0 = -2.0 + 0.5 * k
        up_quad_para = [(x0, -2.0, 0.006), (x0 + 0.25, -2.0, 0.006), (x0 + 0.5, -1.82, 0.006), (x0 + 0.25, -1.82, 0.006)]
        fquad(mb, up_quad_para, sy if k % 2 == 0 else bk, (x0, -1.9, -1))
    for sgn in (-1, 1):
        up_quad(mb, -2.0 if sgn < 0 else 1.94, -1.94 if sgn < 0 else 2.0, -1.8, 2.0, 0.006, C('road_yellow'))
    up_quad(mb, -2, 2, 0.98, 1.02, 0.004, C('concrete', 2))
    up_quad(mb, -0.02, 0.02, -1.8, 2, 0.004, C('concrete', 2))
    up_quad(mb, -1.4, -0.7, 0.3, 0.9, 0.003, C('concrete', 1))
    # Abfluss-Gitter
    bx(mb, (1.3, -0.9, 0.0), (0.6, 0.3, 0.02), 'coal', 2)
    for k in range(4):
        bx(mb, (1.3, -0.9 - 0.1 + k * 0.067, 0.012), (0.6, 0.02, 0.012), 'steel', 3)
    return spec('base_s2_floor', [('base_s2_floor', mb, None, None)], 300)


def s2_wall_frame(mb, x0=-2.0, x1=2.0, top=2.8):
    bx(mb, (0, 0, 0.125), (4.0, 0.28, 0.25), 'concrete', 3)
    bx(mb, (0, 0, top + 0.1), (4.0, 0.28, 0.2), 'werk_navy', 3)
    bx(mb, (0, 0, 2.95), (4.0, 0.3, 0.1), 'coal', 3)
    for x in (-1.94, -1.0, 0.0, 1.0, 1.94):
        w = 0.12 if abs(x) > 1.5 else 0.16
        bx(mb, (x, 0, (0.25 + top) / 2), (w, 0.27, top - 0.25), 'werk_navy', 3 if abs(x) < 1.5 else 2)
    bx(mb, (0, 0, 1.4), (4.0, 0.25, 0.08), 'werk_navy', 4)


def build_s2_wall():
    mb = K.MB()
    rng = random.Random(102)
    s2_fill(mb, rng, -2.0, 2.0, 0.25, 2.8)
    s2_wall_frame(mb)
    for x, z in ((-1.5, 0.6), (0.5, 2.2), (1.5, 1.0)):    # Nieten
        bx(mb, (x, 0.125, z), (0.06, 0.03, 0.06), 'black')
    return spec('base_s2_wall', [('base_s2_wall', mb, None, None)], 300)


def build_s2_gate():
    mb = K.MB()
    rng = random.Random(103)
    ow, oh = 2.4, 2.4
    for s in (-1, 1):
        x0, x1 = sorted((s * (ow / 2 + 0.28), s * 2.0))
        s2_fill(mb, rng, x0, x1, 0.25, oh + 0.15)
        bx(mb, (s * (ow / 2 + 0.14), 0.0, (oh + 0.15) / 2), (0.28, 0.3, oh + 0.15), 'werk_navy', 3)
        bx(mb, (s * 1.6, 0.0, 0.125), (0.8, 0.26, 0.25), 'concrete', 3)
        hz_band(mb, s * (ow / 2 + 0.14) - 0.1, s * (ow / 2 + 0.14) + 0.1, 0.1, 0.9, 0.151, 6, True)
    s2_fill(mb, rng, -2.0, 2.0, oh + 0.15, 2.8)
    bx(mb, (0, 0.0, oh + 0.075), (ow + 0.56, 0.3, 0.15), 'werk_navy', 3)
    bx(mb, (0, 0, 2.9), (4.0, 0.28, 0.2), 'werk_navy', 3)
    bx(mb, (0, 0, 2.95), (4.0, 0.3, 0.1), 'coal', 3)
    bx(mb, (0, 0.0, 0.03), (ow, 0.4, 0.06), 'concrete', 4)
    hz_band(mb, -ow / 2, ow / 2, oh + 0.02, oh + 0.13, 0.151, 14)
    bx(mb, (0, 0.2, 2.68), (0.22, 0.12, 0.2), 'black')
    bx(mb, (0, 0.27, 2.68), (0.15, 0.03, 0.13), 'lamp_amber', emit=True)
    return spec('base_s2_wall_gate', [('base_s2_wall_gate', mb, None, None)], 300)


def build_s2_corner():
    mb = K.MB()
    bx(mb, (0, 0, 0.12), (0.72, 0.72, 0.24), 'concrete', 3)
    bx(mb, (0, 0, 1.62), (0.5, 0.5, 2.76), 'werk_navy', 3)
    bx(mb, (0, 0, 2.9), (0.56, 0.56, 0.2), 'coal', 3)
    for z in (0.55, 0.85):
        bx(mb, (0, 0, z), (0.54, 0.54, 0.15), 'signal' if z < 0.7 else 'black', 3)
    for sx, sy, z, sz in ((0.255, 0.0, 1.7, (0.02, 0.32, 0.5)), (0.0, 0.255, 1.4, (0.3, 0.02, 0.4)),
                          (-0.255, 0.0, 2.1, (0.02, 0.24, 0.3))):
        bx(mb, (sx, sy, z), sz, 'rust', 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, (sx * 0.29, sy * 0.29, 0.3), (0.06, 0.06, 0.08), 'black')
    return spec('base_s2_corner', [('base_s2_corner', mb, None, None)], 300)


def build_s2_pillar():
    mb = K.MB()
    bx(mb, (0, 0, 0.1), (0.6, 0.6, 0.2), 'concrete', 3)
    bx(mb, (0, 0, 1.55), (0.12, 0.34, 2.7), 'werk_navy', 3)      # I-Traeger (Steg + zwei Flansche)
    for s in (-1, 1):
        bx(mb, (s * 0.13, 0, 1.55), (0.04, 0.34, 2.7), 'werk_navy', 4)
    for k in range(4):
        bx(mb, (0, 0, 0.3 + k * 0.15), (0.34, 0.36, 0.15), 'signal' if k % 2 == 0 else 'black', 3)
    bx(mb, (0, 0, 2.93), (0.5, 0.5, 0.14), 'coal', 3)
    for s in (-1, 1):
        WC.beam(mb, Vector((s * 0.1, 0, 2.5)), Vector((s * 0.38, 0, 2.86)), 0.1, 0.12, 'werk_navy', 4, x_hint=(0, 1, 0))
    return spec('base_s2_pillar', [('base_s2_pillar', mb, None, None)], 300)


def build_s2_roof():
    mb = K.MB()
    dz = 0.16  # Pfetten (Unterkante) auf Wandhoehe 3,0 m: nichts ragt unter die Decke
    for k in range(8):
        bx(mb, (0, -1.75 + k * 0.5, 3.05 + dz), (4.0, 0.48, 0.1), 'wood', 3 + (k % 3) - 1)
    bx(mb, (0, 0, 3.2 + dz), (4.0, 4.0, 0.12), 'blech_dark', 3)
    for y in (-1.5, 0.0, 1.5):
        bx(mb, (0, y, 2.92 + dz), (4.0, 0.16, 0.16), 'werk_navy', 3)
    for x in (-1.9, 1.9):
        bx(mb, (x, 0, 2.94 + dz), (0.18, 4.0, 0.12), 'coal', 3)
    return spec('base_s2_roof', [('base_s2_roof', mb, None, None)], 300)


def build_s2_door():
    def leaf(mb, s, cx, w, z0, hh):
        rng = random.Random(7 + s)
        corr(mb, Matrix.Translation((cx, 0.02, z0)), w, hh, 0.05, 0.5,
             lambda i, j, slope: C('blech_light', 3 + (1 if slope > 0 else -1) + rng.choice((0, 0, 1))), 'H', (0.0, 1.0))
        corr(mb, Matrix.Translation((cx, -0.02, z0)) @ Matrix.Rotation(math.pi, 4, 'Z'), w, hh, 0.05, 0.5,
             lambda i, j, slope: C('blech_dark', 3), 'H', (0.0, 1.0))
        bx(mb, (s * (0.015 + w), 0.0, z0 + hh / 2), (0.08, 0.14, hh), 'werk_navy', 3)
        bx(mb, (cx, 0.0, z0 + hh + 0.03), (w, 0.14, 0.06), 'werk_navy', 3)
        hz_band(mb, cx - (w - 0.1) / 2, cx + (w - 0.1) / 2, z0 + 0.06, z0 + 0.2, 0.0, 8, False, 1)

    def lock():
        m, g = K.MB(), K.MB()
        bx(m, (0, 0.14, 1.2), (0.3, 0.1, 0.12), 'black')                        # Riegel
        bx(m, (0, 0.2, 1.2), (0.12, 0.05, 0.08), 'steel', 3)
        bx(m, (0, 0.17, 2.18), (0.7, 0.05, 0.3), 'werk_navy', 3)                 # leerer Rahmen fuer die Preisanzeige
        bx(m, (0, 0.197, 2.18), (0.6, 0.012, 0.2), 'blech_dark', 2)
        bx(m, (-1.0, 0.15, 2.05), (0.18, 0.1, 0.2), 'black')
        bx(g, (-1.0, 0.205, 2.05), (0.12, 0.02, 0.14), 'lamp_amber', emit=True)
        return m, g
    parts = []
    door_common(parts, leaf, lock)
    return spec('room_door_s2', parts, 300, [('price_anchor', (0.0, 0.2, 2.18))])


def build_s2_dome_lamp():
    mb, glow = K.MB(), K.MB()
    tube(mb, [Vector((0, 0, 0)), Vector((0, 0, -0.5))], 0.015, 4, 'black')
    cyl(mb, (0, 0, -0.05), (0, 0, 0.0), 0.1, 8, 'black')
    WC.lathe(mb, (0, 0, 0), [(0.4, -0.84), (0.37, -0.78), (0.28, -0.68), (0.16, -0.57), (0.06, -0.5)], 10,
             [C('coal', 3), C('black', 3), C('coal', 4), C('black', 3)], phase=math.pi / 10)
    cyl(glow, (0, 0, -0.76), (0, 0, -0.82), 0.3, 10, 'lamp_amber', emit=True)
    return spec('base_s2_dome_lamp', [('base_s2_dome_lamp', mb, None, None), ('lamp_glow', glow, None, None)], 400)


def build_s2_grating():
    mb = K.MB()
    bx(mb, (0, 0, 0.02), (2.0, 2.0, 0.04), 'coal', 2)
    for k in range(9):
        bx(mb, (-0.96 + k * 0.24, 0, 0.055), (0.035, 1.9, 0.07), 'steel', 3)
    for y in (-0.9, 0.0, 0.9):
        bx(mb, (0, y, 0.045), (1.95, 0.07, 0.05), 'werk_navy', 3)
    for s in (-1, 1):
        bx(mb, (s * 0.99, 0, 0.065), (0.07, 2.0, 0.07), 'signal', 3)
        bx(mb, (0, s * 0.99, 0.065), (2.0, 0.07, 0.07), 'signal', 3)
    return spec('base_s2_grating', [('base_s2_grating', mb, None, None)], 400)


def build_s2_pegboard():
    mb = K.MB()
    bx(mb, (0, 0.03, 0.5), (1.6, 0.05, 1.0), 'blech_dark', 3)
    bx(mb, (0, 0.04, 0.02), (1.7, 0.08, 0.06), 'werk_navy', 3)
    bx(mb, (0, 0.04, 0.98), (1.7, 0.08, 0.06), 'werk_navy', 3)
    for x in (-0.55, -0.1, 0.4):    # Haken-Reihen
        for z in (0.25, 0.65):
            bx(mb, (x, 0.07, z), (0.03, 0.04, 0.03), 'black')
    # Hammer, Schraubenschluessel, Zange, Saege
    bx(mb, (-0.55, 0.09, 0.5), (0.05, 0.03, 0.36), 'wood', 3)
    bx(mb, (-0.55, 0.09, 0.72), (0.2, 0.05, 0.08), 'steel', 3)
    bx(mb, (-0.1, 0.09, 0.45), (0.05, 0.03, 0.4), 'orange', 3)
    cyl(mb, (-0.1, 0.09, 0.67), (-0.1, 0.12, 0.67), 0.07, 6, 'orange', 4)
    for s in (-1, 1):
        bx(mb, (0.4 + s * 0.04, 0.09, 0.42), (0.03, 0.03, 0.36), 'werk_navy', 3)
    bx(mb, (0.4, 0.09, 0.62), (0.14, 0.04, 0.08), 'steel', 3)
    WC.prism(mb, [(0.62, 0.075, 0.2), (0.78, 0.075, 0.2), (0.78, 0.075, 0.85), (0.7, 0.075, 0.92), (0.62, 0.075, 0.6)],
             (0, 0.015, 0), 'steel', 4)
    bx(mb, (0.7, 0.09, 0.2), (0.08, 0.04, 0.1), 'wood', 3)
    bx(mb, (-0.75, 0.1, 0.25), (0.1, 0.05, 0.15), 'signal', 3)
    return spec('base_s2_pegboard', [('base_s2_pegboard', mb, None, None)], 400)


def build_s2_crate():
    mb = K.MB()
    bx(mb, (0, 0, 0.26), (0.88, 0.58, 0.5), 'werk_green', 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, (sx * 0.42, sy * 0.27, 0.27), (0.08, 0.08, 0.54), 'werk_navy', 3)
    for z in (0.03, 0.52):
        bx(mb, (0, 0, z), (0.92, 0.62, 0.06), 'werk_navy', 3)
    bx(mb, (0, 0.3, 0.3), (0.3, 0.02, 0.16), 'signal', 3)
    bx(mb, (0, 0.31, 0.3), (0.2, 0.01, 0.04), 'black')
    return spec('base_s2_crate', [('base_s2_crate', mb, None, None)], 400)


# ------------------------------------------------------------------ Stufe 3 "Fabrikhalle" (weiss/navy, Oberlichter, Orange)

def s3_fill(mb, x0, x1, z0, z1):
    bx(mb, ((x0 + x1) / 2, 0.0, (z0 + z1) / 2), (x1 - x0, 0.2, z1 - z0), 'cream', 4)
    # navy Sockelband + orange Linie
    if z0 < 1.0 < z1:
        bx(mb, ((x0 + x1) / 2, 0.0, 0.7), (x1 - x0, 0.22, 0.5), 'werk_navy', 3)
        bx(mb, ((x0 + x1) / 2, 0.115, 1.0), (x1 - x0, 0.02, 0.05), 'orange', 3)
    n = int(round((x1 - x0) / 1.0)) if x1 - x0 > 3 else 1
    for k in range(1, n):
        bx(mb, (x0 + (x1 - x0) * k / n, 0.1, (z0 + z1) / 2), (0.02, 0.01, z1 - z0), 'concrete', 4)


def build_s3_floor():
    mb = K.MB()
    bx(mb, (0, 0, -0.1), (4.0, 4.0, 0.2), 'concrete', 4)
    for xc in (-1, 1):
        bx(mb, (xc, 0, 0.0), (0.02, 3.96, 0.004), 'concrete', 2)
        bx(mb, (0, xc, 0.0), (3.96, 0.02, 0.004), 'concrete', 2)
    og = C('orange', 3)
    up_quad(mb, -2, 2, -2.0, -1.92, 0.006, og)
    up_quad(mb, -2.0, -1.92, -1.92, 2.0, 0.006, og)
    up_quad(mb, 1.92, 2.0, -1.92, 2.0, 0.006, og)
    up_quad(mb, -1.92, 1.92, 1.92, 2.0, 0.006, og)
    up_quad(mb, -1.2, -0.4, 0.5, 1.1, 0.003, C('concrete', 6))      # Glanz
    up_quad(mb, 0.4, 1.3, -1.3, -0.6, 0.003, C('concrete', 6))
    return spec('base_s3_floor', [('base_s3_floor', mb, None, None)], 300)


def s3_wall_frame(mb):
    bx(mb, (0, 0, 0.1), (4.0, 0.26, 0.2), 'concrete', 4)
    bx(mb, (0, 0, 2.82), (4.0, 0.28, 0.36), 'werk_navy', 3)
    bx(mb, (0, 0, 2.55), (4.0, 0.24, 0.1), 'white', 3)


def build_s3_wall():
    mb = K.MB()
    s3_fill(mb, -2.0, 2.0, 0.2, 2.64)
    s3_wall_frame(mb)
    bx(mb, (0.8, 0.12, 1.6), (0.7, 0.03, 0.7), 'werk_navy', 3)        # Wandschild (ohne Schrift)
    return spec('base_s3_wall', [('base_s3_wall', mb, None, None)], 300)


def build_s3_wall_glass():
    mb, gl = K.MB(), K.MB()
    bx(mb, (0, 0, 0.45), (4.0, 0.22, 0.9), 'cream', 4)
    bx(mb, (0, 0, 0.35), (4.0, 0.24, 0.5), 'werk_navy', 3)
    bx(mb, (0, 0, 0.92), (4.0, 0.26, 0.08), 'white', 4)
    bx(mb, (0, 0, 2.82), (4.0, 0.28, 0.36), 'werk_navy', 3)
    for x in (-1.95, 0.0, 1.95):
        bx(mb, (x, 0, 1.75), (0.1 if abs(x) > 1 else 0.14, 0.2, 1.7), 'werk_navy', 3)
    for z in (1.3, 2.2):
        bx(mb, (0, 0, z), (3.8, 0.12, 0.05), 'werk_navy', 4)
    for xc in (-0.975, 0.975):
        bx(gl, (xc, 0.0, 1.76), (1.8, 0.04, 1.62), 'glass')
    return spec('base_s3_wall_glass', [('base_s3_wall_glass', mb, None, None), ('glass', glass_part('glass', gl), None, None)], 300)


def build_s3_gate():
    mb = K.MB()
    ow, oh = 2.4, 2.4
    for s in (-1, 1):
        x0, x1 = sorted((s * (ow / 2 + 0.28), s * 2.0))
        s3_fill(mb, x0, x1, 0.2, 2.64)
        bx(mb, (s * (ow / 2 + 0.14), 0.0, 1.3), (0.28, 0.3, 2.6), 'werk_navy', 3)
        hz_band(mb, s * (ow / 2 + 0.14) - 0.1, s * (ow / 2 + 0.14) + 0.1, 0.1, 0.7, 0.151, 4, True)
    s3_fill(mb, -2.0, 2.0, oh + 0.1, 2.64)
    bx(mb, (0, 0.0, oh + 0.05), (ow + 0.56, 0.3, 0.1), 'werk_navy', 3)
    bx(mb, (0, 0.14, oh + 0.04), (ow, 0.03, 0.04), 'orange', 3)
    s3_wall_frame(mb)
    bx(mb, (0, 0.0, 0.03), (ow, 0.4, 0.06), 'concrete', 4)
    bx(mb, (0, 0.18, 2.58), (0.34, 0.1, 0.1), 'werk_navy', 3)
    bx(mb, (0, 0.235, 2.58), (0.26, 0.02, 0.05), 'plastic_green', 3)
    return spec('base_s3_wall_gate', [('base_s3_wall_gate', mb, None, None)], 300)


def build_s3_corner():
    mb = K.MB()
    bx(mb, (0, 0, 0.12), (0.7, 0.7, 0.24), 'concrete', 3)
    bx(mb, (0, 0, 1.62), (0.5, 0.5, 2.76), 'werk_navy', 3)
    bx(mb, (0, 0, 2.9), (0.56, 0.56, 0.2), 'werk_navy', 4)
    bx(mb, (0, 0, 1.0), (0.54, 0.54, 0.1), 'orange', 3)
    for dx, dy in ((0.255, 0.0), (-0.255, 0.0), (0.0, 0.255), (0.0, -0.255)):
        bx(mb, (dx, dy, 1.9), (0.02 if dx else 0.28, 0.02 if dy else 0.28, 1.2), 'white', 4)
    return spec('base_s3_corner', [('base_s3_corner', mb, None, None)], 300)


def build_s3_pillar():
    mb = K.MB()
    bx(mb, (0, 0, 0.1), (0.6, 0.6, 0.2), 'concrete', 3)
    bx(mb, (0, 0, 1.55), (0.3, 0.3, 2.7), 'werk_navy', 3)
    for k in range(4):
        bx(mb, (0, 0, 0.3 + k * 0.15), (0.34, 0.34, 0.15), 'orange' if k % 2 == 0 else 'black', 3)
    bx(mb, (0, 0, 2.93), (0.5, 0.5, 0.14), 'werk_navy', 4)
    bx(mb, (0.16, 0, 1.4), (0.02, 0.2, 0.5), 'white', 4)
    return spec('base_s3_pillar', [('base_s3_pillar', mb, None, None)], 300)


def build_s3_roof():
    mb, gl = K.MB(), K.MB()
    for s in (-1, 1):
        bx(mb, (0, s * 1.92, 3.12), (4.0, 0.16, 0.24), 'werk_navy', 3)
        bx(mb, (s * 1.92, 0, 3.1), (0.16, 3.7, 0.2), 'werk_navy', 3)
    bx(mb, (0, 0, 3.12), (3.7, 0.12, 0.2), 'werk_navy', 4)
    bx(mb, (0, 0, 3.1), (0.12, 3.7, 0.2), 'werk_navy', 4)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(gl, (sx * 0.97, sy * 0.97, 3.2), (1.72, 1.72, 0.03), 'glass')
    return spec('base_s3_roof', [('base_s3_roof', mb, None, None), ('glass', glass_part('glass', gl), None, None)], 300)


def build_s3_door():
    def leaf(mb, s, cx, w, z0, hh):
        bx(mb, (cx, 0.0, z0 + hh / 2), (w, 0.06, hh - 0.08), 'blech_light', 4)
        bx(mb, (cx, 0.0, z0 + 0.03), (w, 0.12, 0.08), 'werk_navy', 3)
        bx(mb, (cx, 0.0, z0 + hh - 0.03), (w, 0.12, 0.06), 'werk_navy', 3)
        bx(mb, (s * (0.015 + w), 0.0, z0 + hh / 2), (0.08, 0.12, hh), 'werk_navy', 3)
        bx(mb, (cx, 0.035, z0 + 1.55), (w - 0.3, 0.02, 0.5), 'glass')          # Sichtfenster
        bx(mb, (cx, 0.04, z0 + 0.6), (w - 0.1, 0.02, 0.08), 'orange', 3)
        bx(mb, (s * 0.05, 0.05, z0 + 1.0), (0.04, 0.05, 0.3), 'steel', 3)       # Griff

    def lock():
        m, g = K.MB(), K.MB()
        bx(m, (1.52, 0.17, 1.2), (0.24, 0.06, 0.4), 'werk_navy', 3)
        bx(m, (1.52, 0.205, 1.2), (0.18, 0.012, 0.3), 'coal', 2)
        bx(m, (0.0, 0.17, 2.18), (0.7, 0.05, 0.3), 'werk_navy', 3)
        bx(m, (0.0, 0.197, 2.18), (0.6, 0.012, 0.2), 'coal', 2)
        bx(g, (1.52, 0.215, 1.3), (0.09, 0.015, 0.09), 'plastic_green', emit=True)
        bx(g, (1.52, 0.215, 1.12), (0.09, 0.015, 0.09), 'red', emit=True)
        return m, g
    parts = []
    door_common(parts, leaf, lock)
    return spec('room_door_s3', parts, 300, [('price_anchor', (0.0, 0.2, 2.18))])


def build_s3_highbay():
    mb, glow = K.MB(), K.MB()
    bx(mb, (0, 0, -0.5), (1.1, 0.5, 0.1), 'coal', 3)
    bx(mb, (0, 0, -0.44), (1.0, 0.4, 0.04), 'coal_light', 3)
    for sx in (-1, 1):
        tube(mb, [Vector((sx * 0.45, 0, -0.45)), Vector((sx * 0.45, 0, 0.0))], 0.012, 4, 'black')
        for sy in (-1, 1):
            bx(mb, (sx * 0.5, sy * 0.15, -0.52), (0.08, 0.1, 0.03), 'steel', 3)
    bx(glow, (0, 0, -0.56), (0.98, 0.38, 0.02), 'light', emit=True)
    return spec('base_s3_highbay', [('housing', mb, None, None), ('light_panel', glow, None, None)], 400)


def build_s3_railing():
    mb = K.MB()
    for x in (-2.0 + 0.06, -1.0, 0.0, 1.0, 2.0 - 0.06):
        bx(mb, (x, 0, 0.55), (0.06, 0.06, 1.1), 'orange', 3)
    for z, w in ((1.07, 0.05), (0.6, 0.04)):
        bx(mb, (0, 0, z), (4.0, w, w), 'orange', 4)
    bx(mb, (0, 0, 0.05), (4.0, 0.2, 0.1), 'werk_navy', 3)
    return spec('base_s3_railing', [('base_s3_railing', mb, None, None)], 400)


def build_s3_cabinet():
    mb, led = K.MB(), K.MB()
    bx(mb, (0, 0, 0.9), (0.7, 0.45, 1.8), 'cream', 3)
    bx(mb, (0, 0, 0.04), (0.74, 0.49, 0.08), 'werk_navy', 3)
    bx(mb, (0, 0, 1.82), (0.74, 0.49, 0.05), 'werk_navy', 3)
    bx(mb, (0, 0.226, 0.9), (0.02, 0.01, 1.62), 'concrete', 2)
    for s in (-1, 1):
        bx(mb, (s * 0.2, 0.232, 1.0), (0.04, 0.02, 0.2), 'steel', 3)
    bx(mb, (0, 0.226, 1.5), (0.4, 0.01, 0.18), 'coal', 2)
    for i, nm in enumerate(('plastic_green', 'orange', 'red')):
        bx(led, (-0.12 + i * 0.12, 0.234, 1.5), (0.06, 0.015, 0.06), nm, emit=True)
    return spec('base_s3_cabinet', [('base_s3_cabinet', mb, None, None), ('led', led, None, None)], 400)


# ------------------------------------------------------------------ Main

STAGES = {
    4: [build_s4_floor, build_s4_wall, build_s4_wall_glass, build_s4_gate, build_s4_corner, build_s4_pillar,
        build_s4_roof, build_s4_door, build_s4_led_line, build_s4_plant, build_s4_console, build_s4_teleporter,
        build_s4_map_table],
    3: [build_s3_floor, build_s3_wall, build_s3_wall_glass, build_s3_gate, build_s3_corner, build_s3_pillar, build_s3_roof,
        build_s3_door, build_s3_highbay, build_s3_railing, build_s3_cabinet, build_s3_chute],
    2: [build_s2_floor, build_s2_wall, build_s2_gate, build_s2_corner, build_s2_pillar, build_s2_roof, build_s2_door,
        build_s2_dome_lamp, build_s2_grating, build_s2_pegboard, build_s2_crate],
}


def run(argv):
    stages = [int(a[1]) for a in argv if len(a) == 2 and a[0] == 's' and a[1].isdigit()] or sorted(STAGES)
    builders = [b for s in stages for b in STAGES.get(s, [])]
    only = [a[5:] for a in argv if a.startswith('only=')]
    only = only[0].split(',') if only else None
    do_export = 'noexport' not in argv
    reports = []
    for b in builders:
        sp = b()
        if only and sp['name'] not in only:
            continue
        r = WC.build_model(sp, do_export, False)
        r['name'] = sp['name']
        reports.append(r)
    bad = [(r['name'], r['tris'], r['budget']) for r in reports if not r['ok']]
    print('SUMMARY', json.dumps([(r['name'], r['tris'], r['ok']) for r in reports]))
    print('OVER_BUDGET', json.dumps(bad))
    if do_export and reports:
        p = os.path.join(WC.MODELS, DIR, 'manifest_s2_s4.json')
        data = {'generated_by': 'tools/blender/basis_a3.py', 'license': 'CC0', 'models': {}}
        if os.path.exists(p):
            with open(p, encoding='utf-8') as fh:
                data['models'].update(json.load(fh).get('models', {}))
        for r in reports:
            data['models'][r['name']] = {k: r.get(k) for k in ('tris', 'size_xyz', 'min_xyz', 'max_xyz', 'empties', 'pivots')
                                         if r.get(k) is not None}
        data['models'] = dict(sorted(data['models'].items()))
        with open(p, 'w', encoding='utf-8') as fh:
            json.dump(data, fh, indent=1, ensure_ascii=False)
    return reports




# ------------------------------------------------------------------ Vorschau-Renders (Raum + Modulbogen)

LOOK = {
    2: dict(world=(0.24, 0.2, 0.17), area=(1.0, 0.86, 0.68), power=1400, pts=(1.0, 0.78, 0.5)),
    3: dict(world=(0.55, 0.62, 0.7), area=(1.0, 0.98, 0.94), power=1100, pts=(0.9, 0.95, 1.0)),
    4: dict(world=(0.42, 0.52, 0.62), area=(0.92, 0.97, 1.0), power=2400, pts=(0.55, 0.9, 1.0)),
}


def _engine(sc):
    for eng in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
        try:
            sc.render.engine = eng
            return
        except TypeError:
            continue


def _load(name):
    path = os.path.join(WC.MODELS, DIR, name + '.glb')
    if not os.path.exists(path):      # Stufe-1-Teile (Teleporter, Tisch, Roehre) liegen auf basis-a1; nur fuer die Vorschau
        path = os.path.join(os.environ.get('BASIS_A1_DIR', ''), name + '.glb')
    if not os.path.exists(path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def _place(name, x, y, z=0.0, rot=0.0):
    new = _load(name)
    if not new:
        return None
    root = bpy.data.objects.new('r_' + name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    root.location = (x, y, z)
    root.rotation_euler = (0, 0, rot)
    return root


def _scene(stage, w, h):
    sc = bpy.context.scene
    _engine(sc)
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.image_settings.file_format = 'PNG'
    sc.view_settings.view_transform = 'Standard'
    look = LOOK[stage]
    world = bpy.data.worlds.new('w')
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value = (*look['world'], 1)
    bg.inputs['Strength'].default_value = 0.8
    return sc, look


def _light(name, kind, loc, energy, color, size=4.0):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    if kind == 'AREA':
        ld.size = size
    ob = bpy.data.objects.new(name, ld)
    ob.location = loc
    if kind == 'AREA':
        ob.rotation_euler = (0, 0, 0)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _camera(loc, target, lens=24, ortho=None):
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    if ortho:
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = lens
    cam.data.clip_end = 400
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def render_room(stage):
    """Kleiner Raum aus den Kit-Modulen der Stufe: 3 x 2 Zellen, Rueck- und Linkswand, Tor mit Tuer, Teleporter, Tisch, Roehre."""
    KK.clear_scene()
    out_dir = os.path.join(ROOT, 'docs', 'art', 'ref', 'base_kit_s%d' % stage)
    os.makedirs(out_dir, exist_ok=True)
    sc, look = _scene(stage, 1600, 900)
    s = 'base_s%d_' % stage
    xs, ys = (-4, 0, 4), (2, 6)
    for x in xs:
        for y in ys:
            _place(s + 'floor', x, y)
    side = s + 'wall_glass' if stage >= 3 else s + 'wall'
    for k, x in enumerate(xs):                       # Rueckwand (Raumseite zeigt nach -Y)
        nm = s + 'wall_gate' if k == 1 else (side if k == 0 else s + 'wall')
        _place(nm, x, 8, 0, math.pi)
    _place('room_door_s%d' % stage, 0, 8, 0, math.pi)
    for y in ys:                                     # Linkswand (Raumseite +X)
        _place(side if stage >= 3 else s + 'wall', -6, y, 0, -math.pi / 2)
    for p in ((-6, 8), (6, 8), (-6, 0)):
        _place(s + 'corner', *p)
    _place(s + 'pillar', 0, 0.0)
    tp = 'teleporter_s4' if stage == 4 else 'teleporter_s1'
    _place(tp, 3.4, 5.6, 0, math.pi)
    _place('map_table_s4' if stage == 4 else 'map_table_s1', -2.2, 3.0, 0, 0.35)
    _place('wood_chute_s3' if stage >= 3 else 'wood_chute_s1', -6, 4.0, 0, -math.pi / 2)
    deco = {
        2: ((s + 'crate', 5.0, 4.2, 0.4), (s + 'crate', 5.2, 5.0, 0.1), (s + 'grating', 1.0, 2.0, 0.0),
            (s + 'pegboard', 3.0, 7.85, math.pi, 0.9), ('base_s1_barrel', -5.2, 7.2, 0.0)),
        3: ((s + 'railing', 1.0, 1.2, 0.0), (s + 'cabinet', 5.2, 7.4, math.pi), (s + 'cabinet', 4.4, 7.4, math.pi)),
        4: ((s + 'plant', -5.2, 7.2, 0), (s + 'plant', 5.3, 0.8, 0), (s + 'console', 0.8, 7.5, math.pi),
            (s + 'plant', 5.4, 7.4, 0)),
    }[stage]
    for d in deco:
        _place(d[0], d[1], d[2], d[4] if len(d) > 4 else 0.0, d[3])
    KK.human(0.6, 2.2)
    _light('key', 'AREA', (0, 4, 6.5), look['power'], look['area'], 9.0)
    _light('fill', 'AREA', (8, -2, 5), look['power'] * 0.35, look['area'], 6.0)
    _light('pad', 'POINT', (3.4, 5.0, 1.4), 220 if stage == 4 else 120, look['pts'])
    _light('tbl', 'POINT', (-2.2, 3.0, 1.7), 120, look['pts'])
    _camera((9.6, -3.6, 6.2), (-0.3, 4.4, 1.0), lens=24)
    sc.render.filepath = os.path.join(out_dir, 'render.png')
    bpy.ops.render.render(write_still=True)
    print('RENDER', sc.render.filepath)


def render_modules(stage):
    """Bogen aller Module der Stufe nebeneinander (Kontrolle von Raster, Masse und Deko)."""
    KK.clear_scene()
    out_dir = os.path.join(ROOT, 'docs', 'art', 'ref', 'base_kit_s%d' % stage)
    sc, look = _scene(stage, 1800, 800)
    s = 'base_s%d_' % stage
    row1 = [s + n for n in ('floor', 'wall', 'wall_glass', 'wall_gate', 'corner', 'pillar', 'roof')]
    row2 = ['room_door_s%d' % stage] + [s + n for n in ('led_line', 'plant', 'console', 'dome_lamp', 'grating', 'pegboard',
                                                         'crate', 'highbay', 'railing', 'cabinet')]
    x = 0.0
    for nm in row1:
        if _place(nm, x, 0):
            if nm.endswith('wall_gate'):
                _place('room_door_s%d' % stage, x, 0)
        x += 4.6
    x = 0.0
    for nm in row2:
        if nm.startswith('room_door'):
            x += 0.0
        if _place(nm, x, -4.5 if not nm.startswith('room_door') else -4.5):
            x += 2.6
    _light('key', 'AREA', (14, -3, 12), look['power'] * 1.4, look['area'], 14.0)
    _camera((15, -22, 14), (14.0, -3, 1.2), ortho=30)
    sc.render.filepath = os.path.join(out_dir, 'modules.png')
    bpy.ops.render.render(write_still=True)
    print('RENDER', sc.render.filepath)


if __name__ == '__main__':
    _argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _rooms = [int(a[5:]) for a in _argv if a.startswith('room=')]
    if _rooms:
        for _st in _rooms:
            render_room(_st)
            render_modules(_st)
    else:
        run(_argv)
    print('DONE')
