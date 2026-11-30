"""KAHLSCHLAG – Paket I: Gueter-Ergaenzung (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_goods_i.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/goods/<id>.glb (manifest.json wird ergaenzt), Einzelvorschauen
docs/art/werk/goods/<id>.png und den Bogen docs/art/preview_werk_goods_i.png.

Wie Paket B (werk_goods.py): Breite (X) <= 1,2 m, Hoehe <= 0,9 m, Ursprung unten mittig, auf ein
Band-Feld zentriert, Laufrichtung Y, Budget <= 400 Dreiecke.
good_future: Siegel als eigenes Objekt "seal" (Farbe je Druckvorlage tauschbar).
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
import werk_goods as G  # noqa: E402  (Helfer top_M, flat_rect, heap)

K, KK, C, box = W.K, W.KK, W.C, W.box
DIR = 'goods'
CELL_FP = (-1.0, 1.0, -1.0, 1.0)
MAX_H = 0.9


def spec(name, parts, view=None):
    s = {'name': name, 'dir': DIR, 'budget': (0, 400), 'parts': parts, 'footprint': CELL_FP}
    if view:
        s['view'] = view
    return s


def good_glue():
    """Zwei Leimeimer mit Deckel und Buegel auf einem Brett, Aufdruck LEIM."""
    mb = K.MB()
    box(mb, (0, 0, 0.02), (0.9, 0.5, 0.04), 'wood_light', 3, bevel=0)
    for x in (-0.22, 0.22):
        z0 = 0.04
        W.lathe(mb, (x, 0, z0), [(0, 0), (0.15, 0), (0.16, 0.1), (0.17, 0.3), (0.175, 0.33), (0, 0.33)], 8,
                [C('white', 2), C('white', 4), C('ochre'), C('ochre', 4), C('ochre', 5)], phase=math.pi / 8)
        KK.add_text_cyl(mb, 'LEIM', (x, 0), 0.178, z0 + 0.15, 0.065, C('white', 5), angle_center=math.radians(65))
        # Buegel (drei Segmente) mit Griff
        pts = [Vector((x - 0.17, 0, z0 + 0.28)), Vector((x - 0.1, 0, z0 + 0.42)), Vector((x + 0.1, 0, z0 + 0.42)),
               Vector((x + 0.17, 0, z0 + 0.28))]
        W.pipe(mb, pts, 0.008, 'steel', 4, sides=3, cap=False)
        box(mb, (x, 0, z0 + 0.42), (0.12, 0.035, 0.035), 'black', bevel=0)
        # Leimnase am Rand
        K.add_shape(mb, K.OCTA, (x + 0.12, 0.1, z0 + 0.315), (0.04, 0.03, 0.015), None,
                    lambda n: C('cream', 4), smooth=False)
    return spec('good_glue', [('good_glue', mb)])


def good_ash():
    """Grauer Big-Bag mit vier Schlaufen, Aufdruck ASCHE – ZERTIFIZIERBAR."""
    mb = K.MB()
    sx, sy, sz = 0.9, 0.9, 0.72
    # leicht bauchiger Sack: Lathe mit 4 Seiten (Kanten 45 Grad)
    W.lathe(mb, (0, 0, 0), [(0, 0), (0.62, 0), (0.67, 0.35), (0.64, sz), (0, sz + 0.07)], 4,
            [C('fence_grey', 2), C('fence_grey', 3), C('fence_grey', 4), C('fence_grey', 5)], phase=math.pi / 4)
    # Naehte senkrecht an den Ecken
    for sxx in (-1, 1):
        for syy in (-1, 1):
            x, y = sxx * 0.445, syy * 0.445
            # Schlaufen oben (Buegel in Diagonalrichtung)
            d = Vector((sxx, syy, 0)).normalized()
            a = Vector((x, y, sz - 0.02)) - d * 0.04
            W.pipe(mb, [a, a + Vector((0, 0, 0.13)) - d * 0.1], 0.02, 'tarp_blue', 3, sides=3, cap=False)
    # Einfuellstutzen oben
    # Etikett vorn
    W.quad(mb, [(-0.31, 0.492, 0.25), (0.31, 0.492, 0.25), (0.31, 0.492, 0.55), (-0.31, 0.492, 0.55)],
           C('white', 4), (0, 0, 0.4))
    W.text(mb, 'ASCHE –', (0, 0.4985, 0.465), 0.075, C('black'), facing='+Y')
    W.text(mb, 'ZERTIFIZIERBAR', (0, 0.4985, 0.335), 0.045, C('black'), facing='+Y')
    return spec('good_ash', [('good_ash', mb)])


def good_coal():
    """Flache Kohlewanne mit Kohlebrocken (dunkel, einzelne helle Glanzflaechen)."""
    mb = K.MB()
    sx, sy, h, t = 1.0, 1.4, 0.24, 0.03
    box(mb, (0, 0, t / 2 + 0.06), (sx, sy, t), 'steel', 2, bevel=0)
    for s in (-1, 1):
        box(mb, (s * (sx - t) / 2, 0, h / 2 + 0.06), (t, sy, h), 'blech', 3, bevel=0)
        box(mb, (0, s * (sy - t) / 2, h / 2 + 0.06), (sx - 2 * t, t, h), 'blech', 3, bevel=0)
        box(mb, (0, s * (sy / 2 + 0.03), h * 0.7 + 0.06), (0.3, 0.06, 0.04), 'orange', bevel=0)  # Griffe
    for x in (-0.35, 0.35):
        box(mb, (x, 0, 0.03), (0.1, sy - 0.1, 0.06), 'blech_dark', bevel=0)   # Kufen
    rng = random.Random(7)
    G.heap(mb, 0, 0, 0.46, 0.36, 3, 8, ['coal', 'coal', 'coal_light', 'oil'], rng, z0=0.08, squash=1.4)
    for k in range(9):
        x, y = rng.uniform(-0.38, 0.38), rng.uniform(-0.55, 0.55)
        K.add_shape(mb, K.OCTA, (x, y, 0.27 + rng.uniform(0, 0.06) - 0.3 * (abs(x) + abs(y) * 0.6)),
                    (0.07, 0.06, 0.05), None, lambda n: C('coal_light' if n.z > 0.5 else 'coal'), smooth=False,
                    rot=rng.uniform(0, 3))
    return spec('good_coal', [('good_coal', mb)])


def good_oil_barrel():
    """Zwei stehende Fass auf Palette, schwarz mit oranger Banderole, ohne Logo."""
    mb = K.MB()
    # Palette 1,2 x 0,8 m (laengs X), Hoehe 0,12
    box(mb, (0, 0, 0.11), (1.2, 0.8, 0.025), 'wood_light', 3, bevel=0)
    for x in (-0.55, 0, 0.55):
        box(mb, (x, 0, 0.05), (0.1, 0.8, 0.1), 'wood', 2, bevel=0)
    for y in (-0.35, 0.35):
        box(mb, (0, y, 0.11), (1.2, 0.1, 0.026), 'wood_light', 4, bevel=0)
    for x in (-0.29, 0.29):
        z0 = 0.123
        H = 0.76
        r = 0.28
        prof = [(0, 0), (r, 0), (r, 0.33), (r, 0.45), (r, H), (0, H)]
        W.lathe(mb, (x, 0, z0), prof, 8, [C('oil'), C('coal_light'), C('orange'), C('coal_light'), C('oil')],
                phase=math.pi / 8)
        for zz in (0.2, H - 0.2):
            W.lathe(mb, (x, 0, z0 + zz), [(r + 0.012, 0), (r + 0.012, 0.025)], 8, C('oil'), phase=math.pi / 8)
        box(mb, (x + 0.14, 0.05, z0 + H + 0.008), (0.05, 0.05, 0.016), 'steel', 3, bevel=0)
    return spec('good_oil_barrel', [('good_oil_barrel', mb)])


def good_gas_bottles():
    """Buendel aus sechs Gasflaschen (2 x 3) im Gitterrahmen, Kappen orange."""
    mb = K.MB()
    r, H = 0.12, 0.62
    xs, ys = (-0.13, 0.13), (-0.27, 0.0, 0.27)
    for x in xs:
        for y in ys:
            W.lathe(mb, (x, y, 0.06), [(0, 0), (r, 0), (r, H), (0.045, H + 0.07), (0.045, H + 0.16),
                                       (0, H + 0.17)], 6,
                    [C('steel', 2), C('gas_blue'), C('gas_blue', ), C('orange'), C('orange')], phase=math.pi / 6)
    # Rahmen: Bodenplatte, vier Eckpfosten, zwei Gurtrahmen
    box(mb, (0, 0, 0.03), (0.56, 0.84, 0.06), 'blech_dark', bevel=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (sx * 0.27, sy * 0.41, 0.42), (0.04, 0.04, 0.78), 'blech', 3, bevel=0)
    for z in (0.5,):
        for s in (-1, 1):
            box(mb, (s * 0.27, 0, z), (0.03, 0.82, 0.03), 'signal', 4, bevel=0)
            box(mb, (0, s * 0.41, z), (0.52, 0.03, 0.03), 'signal', 4, bevel=0)
    return spec('good_gas_bottles', [('good_gas_bottles', mb)])


def good_seedling():
    """Anzuchttray mit 12 identischen Mini-Setzlingen, Etikett AUSGLEICH."""
    mb = K.MB()
    box(mb, (0, 0, 0.05), (0.6, 0.8, 0.1), 'pot_black', bevel=0)
    W.quad(mb, [(-0.28, -0.38, 0.101), (0.28, -0.38, 0.101), (0.28, 0.38, 0.101), (-0.28, 0.38, 0.101)],
           C('soil_dark'), (0, 0, 0))
    for i in range(3):
        for j in range(4):
            x, y = -0.18 + i * 0.18, -0.27 + j * 0.18
            W.prism(mb, [(x - 0.008, y - 0.006, 0.1), (x + 0.008, y - 0.006, 0.1), (x, y + 0.009, 0.1)],
                    (0, 0, 0.11), 'green', 2)
            K.add_shape(mb, K.OCTA, (x, y, 0.22), (0.045, 0.03, 0.018), None,
                        lambda n: C('plastic_green' if n.z > 0 else 'green'), smooth=False, rot=0.6)
    # Etikett-Stecker vorn
    box(mb, (0, 0.405, 0.12), (0.4, 0.01, 0.09), 'white', 4, bevel=0)
    W.text(mb, 'AUSGLEICH', (0, 0.4105, 0.1), 0.042, C('green', 1), facing='+Y')
    return spec('good_seedling', [('good_seedling', mb)])


def good_future():
    """Dicker Aktenordner (liegend) mit steigender Kurve, Rueckenschild TERMINKONTRAKT, Siegel 'seal'."""
    mb = K.MB()
    sx, sy, sz = 1.0, 0.72, 0.22
    t = 0.02
    # Deckel unten/oben (navy), Papierblock, Ruecken vorn (+Y)
    box(mb, (0, 0, sz / 2), (sx, sy, sz), 'navy', 3, bevel=0)
    # Papierkanten (hinten, links, rechts) als eingelegte Flaechen
    e = 0.002
    for q, ins in (([(-sx / 2 + 0.02, -sy / 2 - e, t), (sx / 2 - 0.02, -sy / 2 - e, t),
                     (sx / 2 - 0.02, -sy / 2 - e, sz - t), (-sx / 2 + 0.02, -sy / 2 - e, sz - t)], (0, 0, sz / 2)),
                   ([(sx / 2 + e, -sy / 2 + 0.02, t), (sx / 2 + e, sy / 2 - 0.04, t),
                     (sx / 2 + e, sy / 2 - 0.04, sz - t), (sx / 2 + e, -sy / 2 + 0.02, sz - t)], (0, 0, sz / 2)),
                   ([(-sx / 2 - e, -sy / 2 + 0.02, t), (-sx / 2 - e, sy / 2 - 0.04, t),
                     (-sx / 2 - e, sy / 2 - 0.04, sz - t), (-sx / 2 - e, -sy / 2 + 0.02, sz - t)], (0, 0, sz / 2))):
        W.quad(mb, q, C('paper'), ins)
    # Rueckenschild + Griffloch
    W.quad(mb, [(-0.46, sy / 2 + 0.002, sz / 2 - 0.055), (0.26, sy / 2 + 0.002, sz / 2 - 0.055),
                (0.26, sy / 2 + 0.002, sz / 2 + 0.055), (-0.46, sy / 2 + 0.002, sz / 2 + 0.055)], C('white', 4),
           (0, 0, sz / 2))
    W.text(mb, 'TERMINKONTRAKT', (-0.1, sy / 2 + 0.0035, sz / 2 - 0.025), 0.05, C('navy', 2), facing='+Y')
    W.quad(mb, [(0.335, sy / 2 + 0.002, sz / 2 - 0.045), (0.425, sy / 2 + 0.002, sz / 2 - 0.045),
                (0.425, sy / 2 + 0.002, sz / 2 + 0.045), (0.335, sy / 2 + 0.002, sz / 2 + 0.045)], C('black'),
           (0, 0, sz / 2))
    # Kurve nach oben auf dem Deckel (Achsen + Kurvensegmente + Pfeilspitze)
    Mt = G.top_M(0, 0, sz + 0.001)
    G.flat_rect(mb, Mt, -0.42, -0.22, -0.40, 0.25, 'white', 4)
    G.flat_rect(mb, Mt, -0.42, -0.22, 0.3, -0.20, 'white', 4)
    pts = [(-0.38, -0.17), (-0.25, -0.12), (-0.13, -0.14), (0.0, -0.02), (0.12, 0.02), (0.24, 0.2)]
    for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
        a = Mt @ Vector((-u0, 0.003, v0))
        b = Mt @ Vector((-u1, 0.003, v1))
        side = (b - a).cross(Vector((0, 0, 1))).normalized() * 0.013
        W.quad(mb, [a - side, b - side, b + side, a + side], C('green', 4), (a + b) / 2 - Vector((0, 0, 1)))
    tip = Mt @ Vector((-0.24, 0.004, 0.2))
    W.prism(mb, [tip + Vector((0.05, 0.03, 0)), tip + Vector((-0.04, 0.05, 0)), tip + Vector((0.02, -0.07, 0))],
            (0, 0, 0.006), 'green', 4)
    seal = K.MB()
    sp = Mt @ Vector((-0.3, 0.0, 0.12))
    sp.z = sz
    W.lathe(seal, (sp.x, sp.y, sp.z), [(0, 0), (0.08, 0), (0.085, 0.012), (0.05, 0.026), (0, 0.028)], 7,
            [C('seal_red'), C('seal_red'), C('seal_red'), C('ribbon')])
    return spec('good_future', [('good_future', mb), ('seal', seal, (sp.x, sp.y, sp.z))])


def all_specs():
    return [good_glue(), good_ash(), good_coal(), good_oil_barrel(), good_gas_bottles(), good_seedling(),
            good_future()]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    reps = W.run_all([all_specs], DIR, 'goods_i', cols=4, argv=_args)
    bad = [(r['name'], r['size_xyz'], r['min_xyz']) for r in reps
           if r['max_xyz'][2] > MAX_H + 1e-3 or r['size_xyz'][0] > 1.2 + 1e-3 or abs(r['min_xyz'][2]) > 1e-3]
    print('GOODS_LIMITS', bad)
    print('DONE')
