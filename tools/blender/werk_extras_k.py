"""KAHLSCHLAG – Paket K (optional): Flusspumpe und Schaufel (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_extras_k.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/factory/water_pump.glb + water_pump_far.glb und
assets/models/tools/gadgets/shovel.glb (Manifeste der Ordner werden ergaenzt), Einzelvorschauen und den
Bogen docs/art/preview_werk_extras_k.png.

water_pump  2 x 2 Felder (4 x 4 m), Raster und Industriesprache wie Paket A (werk_factory.py).
            Steht am Ufer: die Rueckseite (-Y) ist die Kaimauer zum Wasser. Das Ansaugrohr ragt
            ABSICHTLICH nach hinten ueber die Grundflaeche hinaus (bis y = -3,3, z = -1,6 mit Saugkorb).
            Kein Eingang; Hauptausgang vorn: Empty "out_main" bei (-1, 2, 0.8).
            Bones/Objekte: "impeller" (Kupplung + Luefterrad am Motor, dreht in work), "needle"
            (Manometerzeiger, zittert in work). Actions work (48 Frames), idle. Empty "intake" am Saugkorb.
shovel      Schaufel als Ego-Werkzeug wie die Gadgets (werk_gadgets.py): Ursprung = Griffpunkt der rechten
            Hand am Stiel, Front/Blatt +Y, oben +Z. Actions idle (48 Frames, Loop), use (30 Frames:
            ausholen, nach vorn-unten stechen, anheben und auswerfen; Start == Ende). Empty "fx" in der
            Blattmitte.
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
import werk_factory as WF  # noqa: E402  (control_panel, motor, Fern-Helfer)

K, KK, C, box = W.K, W.KK, W.C, W.box
Z = W.BELT_Z
TAU = 2 * math.pi


# ------------------------------------------------------------------ K1 Flusspumpe

def water_pump():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    # Kaimauer hinten (Ufer), Wasserlinie davor ist nicht Teil des Modells
    box(mb, (0, -1.88, -0.8), (3.9, 0.24, 1.8), 'concrete', 2, bevel=0)
    box(mb, (0, -1.88, 0.14), (3.9, 0.24, 0.08), 'concrete', 4, bevel=0)
    W.hazard_bar(mb, (0, -1.75, 0.105), (3.8, 0.08, 0.01), 'X')
    # Gelaender an der Kaikante
    for k in range(5):
        box(mb, (-1.85 + k * 0.925, -1.82, 0.68), (0.05, 0.05, 1.0), 'signal', 3, bevel=0)
    box(mb, (0, -1.82, 1.18), (3.75, 0.05, 0.05), 'signal', 4, bevel=0)
    box(mb, (0, -1.82, 0.68), (3.75, 0.04, 0.04), 'signal', 3, bevel=0)
    # Pumpensockel + Spiralgehaeuse (Achse X) + Motor
    box(mb, (0.2, -0.4, 0.3), (2.6, 1.0, 0.4), 'concrete', 3, bevel=0)
    px, py, pz = -0.4, -0.4, 0.95
    W.lathe(mb, W.axis_M((px - 0.25, py, pz), (1, 0, 0)), [(0, 0), (0.45, 0), (0.5, 0.08), (0.5, 0.42),
                                                           (0.45, 0.5), (0.2, 0.55), (0, 0.55)], 12,
            [C('blech', 2), C('blech'), C('blech', 4), C('blech'), C('blech', 2), C('blech', 2)])
    box(mb, (px, py, 0.6), (0.6, 0.5, 0.3), 'blech_dark', bevel=0)          # Fuss
    W.cylinder(mb, (px + 0.3, py, pz), (px + 0.7, py, pz), 0.08, 8, 'steel', 4)  # Welle (unter der Haube)
    # Kupplungsschutz (orange Haube, oben offen)
    box(mb, (px + 0.5, py, pz - 0.18), (0.42, 0.5, 0.04), 'orange', bevel=0)
    for s in (-1, 1):
        box(mb, (px + 0.5, py + s * 0.23, pz), (0.42, 0.04, 0.4), 'orange', 3, bevel=0)
    WF.motor(mb, (px + 0.72, py, pz), (px + 1.7, py, pz), 0.3)
    box(mb, (px + 1.2, py, 0.55), (0.9, 0.55, 0.12), 'blech_dark', bevel=0)
    W.cylinder(mb, (px + 1.7, py, pz), (px + 1.82, py, pz), 0.28, 8, 'blech_dark', cap=True)   # Lueftergitter
    for k in range(4):
        box(mb, (px + 1.83, py, pz - 0.15 + k * 0.1), (0.01, 0.4, 0.03), 'black', bevel=0)
    # Ansaugrohr: aus dem Gehaeuse nach hinten, ueber die Kaimauer, hinab ins Wasser (ausserhalb!)
    sp = [(px - 0.25, py, pz), (px - 0.7, py, pz), (px - 0.7, -1.4, pz), (px - 0.7, -2.4, pz),
          (px - 0.7, -3.3, -0.2), (px - 0.7, -3.3, -1.35)]
    W.pipe(mb, sp, 0.18, 'blech', 3, sides=8, cap=False)
    for y in (-1.25, -2.15):
        W.cylinder(mb, (px - 0.7, y - 0.03, pz), (px - 0.7, y + 0.03, pz), 0.25, 8, 'orange')   # Flansche
    W.lathe(mb, (px - 0.7, -3.3, -1.75), [(0, 0), (0.28, 0), (0.28, 0.42), (0.2, 0.45)], 8,
            [C('steel', 2), C('steel', 3), C('steel', 4)])    # Saugkorb
    for k in range(4):
        W.lathe(mb, (px - 0.7, -3.3, -1.7 + k * 0.1), [(0.285, 0), (0.285, 0.03)], 8, C('black'))
    # Stuetzbock fuer das Rohr auf der Kaimauer
    box(mb, (px - 0.7, -1.88, 0.45), (0.4, 0.2, 0.5), 'blech_dark', bevel=0)
    # Druckleitung: aus dem Gehaeuse nach oben, zum Schieber, vor zum Ausgang (-1, 2, 0.8)
    dp = [(px, py, pz + 0.55), (px, py, 1.75), (px, 0.4, 1.75), (-1.0, 0.9, 1.75), (-1.0, 1.25, 1.75),
          (-1.0, 1.25, Z), (-1.0, 1.75, Z)]
    W.pipe(mb, dp, 0.13, 'turq', 3, sides=8, cap=False)
    W.cylinder(mb, (-1.0, 0.58, 1.75), (-1.0, 0.72, 1.75), 0.2, 8, 'orange')              # Schieber
    W.cylinder(mb, (-1.0, 0.65, 1.75), (-1.0, 0.65, 2.2), 0.03, 6, 'steel', 4)
    W.lathe(mb, (-1.0, 0.65, 2.2), [(0, 0), (0.22, 0), (0.22, 0.04), (0, 0.04)], 10,
            [C('red'), C('red', ), C('red')])                                                # Handrad
    for x, y, z in ((px, 0.4, 1.75), (-1.0, 1.25, 1.2)):
        box(mb, (x, y, z / 2 + 0.05), (0.12, 0.12, z - 0.1), 'steel', 2, bevel=0)
    W.port(mb, (-1.0, 2.0, Z), '+Y', 0.7, 0.6, chute=0.15)
    # Manometer an der Druckleitung
    W.cylinder(mb, (px + 0.13, py, 1.4), (px + 0.3, py, 1.4), 0.02, 6, 'steel', 3)
    W.lathe(mb, W.axis_M((px + 0.3, py, 1.4), (1, 0, 0)), [(0, 0), (0.12, 0), (0.12, 0.05), (0, 0.05)], 10,
            [C('steel', 4), C('steel', 3), C('white', 5)])
    # Schaltkasten, Leuchte, Kabelkanal, Durchflussanzeige
    WF.control_panel(mb, 1.3, 1.2, '+Y')
    box(mb, (1.5, 0.3, 0.9), (0.6, 0.35, 1.6), 'blech', bevel=0)
    box(mb, (1.5, 0.48, 1.2), (0.4, 0.01, 0.5), 'blech_dark', bevel=0)
    box(mb, (1.5, 0.485, 1.35), (0.25, 0.01, 0.1), 'lcd', bevel=0, emit=True)
    W.pipe(mb, [(1.5, 0.3, 0.15), (1.5, -0.4, 0.15), (px + 1.2, -0.4, 0.48)], 0.04, 'black', sides=4, cap=False)
    W.lamp(mb, (1.5, 0.3, 1.72))
    for x in (-1.6, 1.6):
        W.hazard_bar(mb, (x, 1.7, 0.105), (0.6, 0.08, 0.01), 'X')
    # Laufrad/Kupplung (dreht) und Manometerzeiger
    imp = K.MB()
    ic = (px + 0.5, py, pz)
    W.cylinder(imp, (ic[0] - 0.08, py, pz), (ic[0] + 0.08, py, pz), 0.14, 8, 'steel', 5)
    for k in range(4):
        a = TAU * k / 4
        Mx = Matrix.Translation(ic) @ Matrix.Rotation(a, 4, 'X')
        KK.box_m(imp, Mx, (0.06, 0.04, 0.3), 'black', bevel=0, offset=(0, 0, 0.1))
    nd = K.MB()
    nc = (px + 0.352, py, 1.4)
    KK.box_m(nd, Matrix.Translation(nc), (0.006, 0.012, 0.09), 'red', bevel=0, offset=(0, 0, 0.035))

    def work(t):
        return {'impeller': {'rot': (0, TAU * 8 * t, 0)},
                'needle': {'rot': (0, -1.0 - 0.06 * math.sin(TAU * 6 * t) - 0.03 * math.sin(TAU * 11 * t), 0)}}
    return {'name': 'water_pump', 'dir': 'factory', 'budget': (1500, 3000),
            'bones': [('impeller', ic, (ic[0] + 0.3, py, pz), 'root'),
                      ('needle', nc, (nc[0] + 0.2, py, nc[2]), 'root')],
            'parts': [('water_pump_body', mb, None, 'root'), ('impeller', imp, ic, 'impeller'),
                      ('needle', nd, nc, 'needle')],
            'empties': [('out_main', (-1.0, 2.0, Z)), ('intake', (px - 0.7, -3.3, -1.75))],
            'actions': {'work': (work, W.LOOP, True), 'idle': WF.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'center': (0, -0.6, 0.2), 'width': 9.5}}


water_pump_far = WF._far('water_pump', (-2, 2, -2, 2), [
    ('box', (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete'),
    ('box', (0, -1.88, -0.8), (3.9, 0.24, 1.8), 'concrete', 2),
    ('box', (0.2, -0.4, 0.75), (2.6, 1.0, 1.3), 'blech'),
    ('box', (-1.0, 0.7, 1.75), (0.3, 2.3, 0.3), 'turq'),
    ('box', (1.5, 0.3, 0.9), (0.6, 0.4, 1.6), 'blech'),
    ('cyl', (-1.1, -1.4, 0.95), (-1.1, -3.3, 0.95), 0.18, 4, 'blech'),
    ('cyl', (-1.1, -3.3, 0.95), (-1.1, -3.3, -1.75), 0.18, 4, 'blech'),
])


# ------------------------------------------------------------------ K2 Schaufel

def _ease(t):
    return W.smooth(t)


def shovel():
    mb = K.MB()
    # Stiel entlang Y: hinten D-Griff (y -0.42), Hand am Stiel bei y = 0, Blatt ab y = 0.78
    W.cylinder(mb, (0, -0.36, 0), (0, 0.8, -0.06), 0.017, 6, 'wood_light')
    # D-Griff (Kunststoff schwarz) am Ende
    W.pipe(mb, [Vector((0, -0.34, 0)), Vector((-0.06, -0.39, 0)), Vector((-0.06, -0.47, 0)),
                Vector((0.06, -0.47, 0)), Vector((0.06, -0.39, 0)), Vector((0, -0.34, 0))], 0.014, 'black', sides=5,
           cap=False)
    # Tuelle + Blatt (leicht gewoelbt, Spitze vorne), Blatt etwas abgeknickt nach unten
    tip0 = Vector((0, 0.8, -0.06))
    W.cylinder(mb, tip0 - Vector((0, 0.1, -0.008)), tip0 + Vector((0, 0.04, -0.004)), 0.024, 6, 'steel', 2)
    th = 0.008
    zc = -0.075

    def P(x, y):
        return Vector((x, y, zc - 0.05 * (y - 0.84) + 0.04 * (x / 0.13) ** 2))
    outline = [(-0.13, 0.84), (0.13, 0.84), (0.135, 1.0), (0.1, 1.1), (0.0, 1.14), (-0.1, 1.1), (-0.135, 1.0)]
    top = [mb.vert(P(x, y)) for x, y in outline]
    bot = [mb.vert(P(x, y) - Vector((0, 0, th))) for x, y in outline]
    ctop = mb.vert(P(0, 0.98))
    cbot = mb.vert(P(0, 0.98) - Vector((0, 0, th)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        mb.face([top[i], top[j], ctop], C('steel', 5), False, inside=P(0, 0.98) - Vector((0, 0, 0.5)))
        mb.face([bot[i], bot[j], cbot], C('steel', 3), False, inside=P(0, 0.98) + Vector((0, 0, 0.5)))
        mid = (P(*outline[i]) + P(*outline[j])) / 2
        mb.face([top[i], top[j], bot[j], bot[i]], C('steel', 2), False, inside=mid - (mid - P(0, 0.98)) * 0.2)
    # Fussauflage (Tritt) an der Blattoberkante
    box(mb, (0, 0.85, -0.068), (0.27, 0.03, 0.012), 'steel', 4, bevel=0)
    # Erdkrumen auf dem Blatt
    for x, y in ((-0.04, 0.95), (0.05, 1.02), (0.0, 0.9)):
        K.add_shape(mb, K.OCTA, P(x, y) + Vector((0, 0, 0.012)), (0.03, 0.025, 0.015), None,
                    lambda nn: C('soil'), smooth=False)
    fx = P(0, 0.98)

    idle_pose = lambda t: {'body': {'rot': (0.012 * math.sin(TAU * t), 0.008 * math.sin(2 * TAU * t), 0.006 *
                                            math.sin(TAU * t + 0.9)),
                                    'loc': (0, 0.001 * math.sin(2 * TAU * t), 0.0025 * math.sin(TAU * t))}}

    def use(t):
        # 0..0.25 ausholen (zurueck/hoch), 0.25..0.45 stechen (vor/unten), 0.45..0.7 anheben,
        # 0.7..0.85 auswerfen (Kippen nach rechts), 0.85..1 zurueck
        keys = [(0.0, (0, 0, 0), (0, 0, 0)), (0.25, (0, -0.12, 0.06), (0.25, 0, 0)),
                (0.45, (0, 0.18, -0.16), (-0.35, 0, 0)), (0.7, (0, 0.05, 0.12), (0.15, 0, 0)),
                (0.85, (0.06, 0.08, 0.14), (0.2, 0.9, -0.2)), (1.0, (0, 0, 0), (0, 0, 0))]
        for (t0, l0, r0), (t1, l1, r1) in zip(keys, keys[1:]):
            if t <= t1:
                f = _ease((t - t0) / (t1 - t0))
                loc = tuple(a + (b - a) * f for a, b in zip(l0, l1))
                rot = tuple(a + (b - a) * f for a, b in zip(r0, r1))
                return {'body': {'loc': loc, 'rot': rot}}
        return {'body': {}}
    return {'name': 'shovel', 'dir': 'tools/gadgets', 'budget': (0, 1200),
            'bones': [('body', (0, 0, 0), (0, 0.1, 0), 'root')],
            'parts': [('shovel_body', mb, None, 'body')], 'empties': [('fx', tuple(fx), 'body')],
            'actions': {'idle': (idle_pose, 48, True), 'use': (use, 30, False)},
            'view': {'action': 'idle', 'frame': 1, 'yaw': 145, 'elev': 24}}


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([water_pump, water_pump_far, shovel], 'factory', 'extras_k', cols=3, argv=_args)
    print('DONE')
