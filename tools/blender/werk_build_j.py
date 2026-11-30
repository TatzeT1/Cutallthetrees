"""KAHLSCHLAG – Paket J: Bau-Ergaenzung zum Fundament-Set (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_build_j.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/build/<id>.glb (manifest.json wird angelegt/ergaenzt), Einzelvorschauen
docs/art/werk/build/<id>.png und den Bogen docs/art/preview_werk_build_j.png.

Konventionen wie tools/blender/build_kit.py (4-m-Raster, Front +Y, <= 300 Dreiecke):
foundation_4x4_skirt  Zellen-Teil, Ursprung = Zellmitte auf Hoehe z = 0 (wie foundation_4x4).
                      Oberseite identisch zu foundation_4x4 (Oberkante z = 1,0, Rasterlinien, Stahlkante),
                      darunter Betonschuerze bis z = -2,0 (Gesamthoehe 3,0 m) mit Fugenmuster
                      (waagrechte Fugen bei z = 0 und -1, senkrechte bei x/y = +-1 auf jeder Seite).
foundation_support    Punkt-Teil, Ursprung = Rasterpunkt unten. Betonstuetze 0,6 x 0,6 m, 5,0 m hoch
                      (Fussplatte, gefaster Schaft, Kopfplatte; Oberkante z = 5,0 -> traegt ein
                      Etagen-Fundament bei 5 m Geschosshoehe).
"""

import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
import build_kit as BK  # noqa: E402  (Mesh-Helfer F, fan, loft, rect_ring, chamfer_slab)

K, KK, C = W.K, W.KK, W.C
DIR = 'build'


def foundation_skirt():
    mb = K.MB()
    h, bottom = 1.0, -2.0
    c, cb, lw = 0.05, 0.03, 0.025
    band = 0.14
    xs = [-2 + c, -1 - lw, -1 + lw, -lw, lw, 1 - lw, 1 + lw, 2 - c]
    lines = {1, 3, 5}
    stains = {(0, 4), (2, 6), (4, 2), (6, 0), (6, 6), (2, 0), (4, 4)}
    G = [[BK.V(mb, (xs[i], xs[j], h)) for j in range(8)] for i in range(8)]
    for i in range(7):
        for j in range(7):
            if i in lines or j in lines:
                cell = C('concrete', 2)
            elif (i, j) in stains:
                cell = C('concrete', 3)
            else:
                cell = C('concrete', 4)
            BK.F(mb, [G[i][j], G[i + 1][j], G[i + 1][j + 1], G[i][j + 1]], cell, (0, 0, 1))
    R1 = BK.rect_ring(mb, -2, 2, -2, 2, h - c)
    sides = [([G[i][0] for i in range(8)], 0, 1, (0, -1, 1)),
             ([G[7][j] for j in range(8)], 1, 2, (1, 0, 1)),
             ([G[i][7] for i in reversed(range(8))], 2, 3, (0, 1, 1)),
             ([G[0][j] for j in reversed(range(8))], 3, 0, (-1, 0, 1))]
    for inner, a, b, out in sides:
        BK.fan(mb, inner, R1[a], R1[b], C('steel', 5), out)
    # Schuerze: Ringe mit Fugenbaendern (dunkel) bei z = 0 und z = -1
    zs = [h - c, h - c - band, 0.02, -0.02, -0.98, -1.02, bottom + cb]
    rings = [R1] + [BK.rect_ring(mb, -2, 2, -2, 2, z) for z in zs[1:]]
    rings.append(BK.rect_ring(mb, -2 + cb, 2 - cb, -2 + cb, 2 - cb, bottom))

    def cells(r, k):
        if r == 0:
            return C('steel', 2 if k == 3 else 3)
        if r in (2, 4):
            return C('concrete', 1)          # Fuge
        if r == 1:
            return C('concrete', 3)
        return C('concrete', 3 if r == 3 else 2)
    BK.loft(mb, rings, cells)
    BK.F(mb, rings[-1], C('concrete', 1), (0, 0, -1))
    # senkrechte Fugen bei +-1 m auf jeder Seite (flache Streifen, 4 mm vor der Flaeche)
    e = 0.004
    for side in ((0, -1), (1, 0), (0, 1), (-1, 0)):
        n = Vector((side[0], side[1], 0))
        t = Vector((-side[1], side[0], 0))
        for u in (-1.0, 1.0):
            p = n * (2 + e) + t * u
            q = [p - t * 0.02 + Vector((0, 0, bottom + 0.05)), p + t * 0.02 + Vector((0, 0, bottom + 0.05)),
                 p + t * 0.02 + Vector((0, 0, h - c - band - 0.02)), p - t * 0.02 + Vector((0, 0, h - c - band - 0.02))]
            BK.F(mb, [BK.V(mb, v) for v in q], C('concrete', 1), n)
    return {'name': 'foundation_4x4_skirt', 'dir': DIR, 'budget': (0, 300),
            'parts': [('foundation_4x4_skirt', mb, None, None)], 'footprint': (-2, 2, -2, 2),
            'view': {'human': (2.6, 0), 'markers': False, 'center': (0, 0, -0.4), 'width': 9.0}}


def foundation_support():
    mb = K.MB()
    H = 5.0
    # Fussplatte, Schaft (gefaste Kanten), Kopfplatte; Ursprung = Rasterpunkt unten
    BK.chamfer_slab(mb, 0, 0, 0.9, 0.9, 0.0, 0.12, 0.03, C('concrete', 2), C('concrete', 3), C('concrete', 4))
    s, ch = 0.3, 0.04
    oct_ = []
    for z in (0.12, H - 0.15):
        ring = [BK.V(mb, p) for p in ((-s + ch, -s, z), (s - ch, -s, z), (s, -s + ch, z), (s, s - ch, z),
                                      (s - ch, s, z), (-s + ch, s, z), (-s, s - ch, z), (-s, -s + ch, z))]
        oct_.append(ring)
    BK.loft(mb, oct_, lambda r, k: C('concrete', 3 if k % 2 == 0 else 2))
    # Schalungsfugen (waagrecht, flach)
    for z in (1.25, 2.5, 3.75):
        for n in ((0, -1), (1, 0), (0, 1), (-1, 0)):
            nv = Vector((n[0], n[1], 0))
            t = Vector((-n[1], n[0], 0))
            p = nv * (s + 0.003)
            q = [p - t * (s - ch) + Vector((0, 0, z - 0.012)), p + t * (s - ch) + Vector((0, 0, z - 0.012)),
                 p + t * (s - ch) + Vector((0, 0, z + 0.012)), p - t * (s - ch) + Vector((0, 0, z + 0.012))]
            BK.F(mb, [BK.V(mb, v) for v in q], C('concrete', 1), nv)
    # Kopfplatte (Stahl) mit Ankern
    BK.box(mb, (-0.5, -0.5, H - 0.15), (0.5, 0.5, H), BK.shade('steel', 3))
    for x in (-0.38, 0.38):
        for y in (-0.38, 0.38):
            BK.box(mb, (x - 0.03, y - 0.03, H - 0.16), (x + 0.03, y + 0.03, H - 0.1), C('steel', 5), skip=('+z',))
    return {'name': 'foundation_support', 'dir': DIR, 'budget': (0, 300),
            'parts': [('foundation_support', mb, None, None)], 'footprint': (-0.5, 0.5, -0.5, 0.5),
            'view': {'human': (1.2, 0), 'markers': False, 'grid': False}}


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([foundation_skirt, foundation_support], DIR, 'build_j', cols=2, argv=_args)
    print('DONE')
