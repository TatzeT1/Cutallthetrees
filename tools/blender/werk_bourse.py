"""KAHLSCHLAG – Paket L: Waldboerse als Gluecksspiel (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_bourse.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/props/corporate/<id>.glb (Manifest wird zusammengefuehrt), Einzelvorschauen
docs/art/werk/props_corporate/<id>.png und den Bogen docs/art/preview_werk_bourse.png.

Meter, Front = +Y, Ursprung unten mittig.
  trading_terminal  Haendlerpult 2 x 1 m, 1,1 m hoch. Objekte: "chart" (Kurskurve, eigenes Material
                    "chart_screen" mit eigener Textur -> im Spiel tauschen), "btn_buy" (gruen), "btn_sell" (rot),
                    "bell" (Tischglocke am Galgen). Actions: idle, press_buy / press_sell (0,5 s: Knopf 1 cm
                    hinein und zurueck), ring (1 s, gedaempftes Schwingen). Empty "screen_center" vor dem
                    mittleren Monitor.
  ticker_board      Kurstafel 4 x 1 m auf zwei Stelzen, 3,5 m hoch. Objekt "display" (leeres Anzeigefeld,
                    eigenes Material "ticker_display"), Schild "WALDBÖRSE".
  bull_stump        Bronze: Baumstumpf als angreifender Bulle, Sockel 1,5 x 0,8 m, Schild "WACHSTUM".
  bear_log          Bronze: liegender Stamm als schlafender Baer, Sockel 1,5 x 0,8 m, Schild "KORREKTUR".
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
K, KK, C, box = W.K, W.KK, W.C, W.box
DIR = 'props/corporate'
TAU = 2 * math.pi
BUDGET = (0, 1500)
BRONZE = ('copper', 'copper_light', 'gold_dark', 'bottle_brown_light')


# ------------------------------------------------------------------ eigene Materialien (tauschbar)

def _tex_material(mat_name, img_name, w, h, painter, emissive=True):
    m = bpy.data.materials.get(mat_name)
    if m is not None:
        return m
    img = bpy.data.images.new(img_name, w, h, alpha=False)
    px = []
    for y in range(h):
        for x in range(w):
            px += list(painter(x, y)) + [1.0]
    img.pixels[:] = px
    img.pack()
    return K.make_material(mat_name, img, emissive=emissive)


def _chart_painter(x, y):
    """32 x 16: dunkler Bildschirm, Raster, gruene Kurve nach oben mit einem Einbruch."""
    bg = (0.05, 0.08, 0.09)
    if x % 8 == 0 or y % 4 == 0:
        bg = (0.09, 0.13, 0.14)
    curve = [2, 3, 3, 4, 5, 5, 4, 6, 7, 7, 8, 7, 9, 10, 9, 11, 12, 11, 10, 8, 6, 7, 9, 10, 11, 12, 12, 13, 14, 13,
             14, 15]
    cy = curve[x]
    if y == cy or (x > 0 and min(cy, curve[x - 1]) <= y <= max(cy, curve[x - 1])):
        return (0.35, 0.95, 0.4) if x < 18 or x > 21 else (1.0, 0.3, 0.25)
    if y < cy:
        return (bg[0], bg[1] + 0.06, bg[2] + 0.02)
    return bg


def _display_painter(x, y):
    """16 x 4: dunkle LED-Matrix (leer, der User blendet Inhalte ein)."""
    on = (x + y) % 2 == 0
    return (0.07, 0.09, 0.08) if on else (0.03, 0.04, 0.035)


def screen_quad(name, center, size, mat):
    """Callable fuer parts: rechteckige Flaeche (schaut nach +Y) mit UV 0..1 und eigenem Material."""
    def make():
        cx, cy, cz = center
        sx, sz = size
        verts = [(-sx / 2, 0, -sz / 2), (sx / 2, 0, -sz / 2), (sx / 2, 0, sz / 2), (-sx / 2, 0, sz / 2)]
        me = bpy.data.meshes.new(name)
        # Reihenfolge so, dass die Normale nach +Y zeigt
        me.from_pydata(verts, [], [(0, 3, 2, 1)])
        uv = me.uv_layers.new(name='UVMap')
        uvs = [(0, 0), (0, 1), (1, 1), (1, 0)]
        for li, loop in enumerate(me.polygons[0].loop_indices):
            uv.data[loop].uv = uvs[li]
        me.materials.append(mat())
        me.update()
        if me.polygons[0].normal.y < 0:
            me.polygons[0].flip()
            me.update()
        ob = bpy.data.objects.new(name, me)
        ob.location = Vector(center)
        bpy.context.scene.collection.objects.link(ob)
        return ob
    return make


# ------------------------------------------------------------------ Haendlerpult

DESK_Z = 0.74


def monitor(mb, x, yaw, scr_col='screen'):
    """Monitor auf Standfuss: Gehaeuse 0,6 x 0,36, Bildschirmflaeche nach vorn (lokal +Y)."""
    M = Matrix.Translation((x, 0.05, DESK_Z)) @ Matrix.Rotation(yaw, 4, 'Z')
    KK.box_m(mb, M, (0.22, 0.16, 0.015), 'blech_dark', bevel=0, offset=(0, -0.05, 0.0075))
    KK.box_m(mb, M, (0.05, 0.03, 0.06), 'blech_dark', bevel=0, offset=(0, -0.08, 0.04))
    KK.box_m(mb, M, (0.62, 0.04, 0.3), 'black', bevel=0, offset=(0, -0.05, 0.2))
    KK.box_m(mb, M, (0.58, 0.004, 0.26), scr_col, bevel=0, offset=(0, -0.028, 0.2))
    return M


def trading_terminal():
    mb = K.MB()
    # Pult: Korpus mit Front-Blende (leicht schraeg), Tischplatte, Fussleiste
    box(mb, (0, -0.05, 0.36), (1.9, 0.8, 0.68), 'blech_dark', bevel=0)
    box(mb, (0, 0.0, DESK_Z - 0.03), (2.0, 1.0, 0.06), 'navy', 4, bevel=0)
    box(mb, (0, 0.47, DESK_Z - 0.03), (2.0, 0.06, 0.065), 'gold', bevel=0)
    box(mb, (0, 0.36, 0.05), (1.88, 0.06, 0.1), 'black', bevel=0)
    Mf = Matrix.Translation((0, 0.38, 0.38)) @ Matrix.Rotation(-0.12, 4, 'X')
    KK.box_m(mb, Mf, (1.86, 0.03, 0.62), 'navy', 3, bevel=0)
    for k in range(5):
        KK.box_m(mb, Mf, (0.01, 0.032, 0.56), 'navy', 2, bevel=0, offset=(-0.74 + k * 0.37, 0.0, 0))
    KK.box_m(mb, Mf, (1.6, 0.032, 0.03), 'gold', bevel=0, offset=(0, 0.0, 0.24))
    # Drei Monitore: Mitte gerade, Seiten eingeschwenkt
    monitor(mb, -0.66, -0.32)
    monitor(mb, 0.0, 0.0, scr_col='black')
    monitor(mb, 0.66, 0.32)
    # Seitenmonitore: Balken und Zahlen-Kaestchen als Geometrie (keine Schrift)
    for sx, yaw in ((-0.66, -0.32), (0.66, 0.32)):
        M = Matrix.Translation((sx, 0.05, DESK_Z)) @ Matrix.Rotation(yaw, 4, 'Z')
        for k in range(5):
            up = (k * 7 + (1 if sx > 0 else 3)) % 3 != 0
            KK.box_m(mb, M, (0.3, 0.003, 0.025), 'lcd' if up else 'red', bevel=0,
                     offset=(-0.08, -0.025, 0.3 - k * 0.045), emit=True)
            KK.box_m(mb, M, (0.12, 0.003, 0.025), 'steam', bevel=0, offset=(0.18, -0.025, 0.3 - k * 0.045))
    # Tastatur, Telefon, Kaffeebecher, Ablage
    box(mb, (0, 0.27, DESK_Z + 0.015), (0.5, 0.17, 0.03), 'black', bevel=0)
    for r in range(3):
        box(mb, (0, 0.22 + r * 0.05, DESK_Z + 0.032), (0.45, 0.035, 0.006), 'blech', bevel=0)
    box(mb, (-0.62, 0.28, DESK_Z + 0.03), (0.2, 0.16, 0.06), 'black', bevel=0)
    W.cylinder(mb, (-0.7, 0.28, DESK_Z + 0.08), (-0.54, 0.28, DESK_Z + 0.08), 0.025, 6, 'black')
    W.lathe(mb, (0.42, 0.25, DESK_Z), [(0, 0), (0.04, 0), (0.045, 0.11), (0.04, 0.11), (0.036, 0.1), (0, 0.1)], 8,
            [C('white', 4), C('white', 5), C('white', 6), C('white', 3), C('coffee')])
    # Knopf-Sockel (fest): Ring + Warnstreifen-Kragen
    for x in (-0.3, 0.3):
        W.lathe(mb, (x, 0.38, DESK_Z), [(0, 0), (0.11, 0), (0.11, 0.03), (0.085, 0.035),
                                                          (0, 0.035)], 12,
                [C('black'), C('black'), C('steel', 4), C('black')])
    # Glockengalgen rechts hinten
    gx, gy = 0.88, -0.32
    box(mb, (gx, gy, DESK_Z + 0.01), (0.14, 0.14, 0.02), 'gold_dark', bevel=0)
    W.cylinder(mb, (gx, gy, DESK_Z + 0.02), (gx, gy, 1.08), 0.012, 6, 'gold')
    W.cylinder(mb, (gx, gy, 1.07), (gx - 0.2, gy, 1.07), 0.01, 6, 'gold')
    W.lathe(mb, (gx, gy, 1.075), [(0, 0), (0.018, 0), (0, 0.025)], 6, C('gold_light'))
    # Bewegte Teile
    parts = [('trading_terminal_body', mb, None, 'root')]
    bones = []
    for name, x, col in (('btn_buy', -0.3, 'green'), ('btn_sell', 0.3, 'red')):
        b = K.MB()
        z0 = DESK_Z + 0.035
        W.lathe(b, (x, 0.38, z0), [(0, 0), (0.08, 0), (0.08, 0.025), (0.07, 0.045), (0.04, 0.055), (0, 0.058)], 12,
                [C(col, emit=True), C(col, emit=True), C(col, emit=True), C(col, emit=True), C(col, emit=True)])
        piv = (x, 0.38, z0)
        bones.append((name, piv, (x, 0.38, z0 - 0.1), 'root'))   # Bone zeigt nach unten: loc y + = hinein
        parts.append((name, b, piv, name))
    bl = K.MB()
    hp = Vector((gx - 0.18, gy, 1.065))
    W.cylinder(bl, hp, hp - Vector((0, 0, 0.05)), 0.006, 4, 'gold_dark')
    W.lathe(bl, (hp.x, hp.y, hp.z - 0.17), [(0, 0), (0.075, 0), (0.08, 0.01), (0.06, 0.05), (0.04, 0.1),
                                            (0.035, 0.12), (0.012, 0.125), (0, 0.125)], 10,
            [C('gold_dark'), C('gold'), C('gold_light'), C('gold'), C('gold_light'), C('gold'), C('gold')])
    K.add_shape(bl, K.OCTA, (hp.x, hp.y, hp.z - 0.165), (0.018, 0.018, 0.018), None, lambda n: C('gold_dark'),
                smooth=False)
    bones.append(('bell', tuple(hp), tuple(hp + Vector((0.1, 0, 0))), 'root'))   # Bone-Y = Welt-X
    parts.append(('bell', bl, tuple(hp), 'bell'))
    # chart: Kurskurve auf dem mittleren Monitor (eigenes Material)
    scr = Vector((0.0, 0.05 - 0.028 + 0.0025, DESK_Z + 0.2))
    chart_mat = lambda: _tex_material('chart_screen', 'chart_screen', 32, 16, _chart_painter)  # noqa: E731
    parts.append(('chart', screen_quad('chart', tuple(scr), (0.56, 0.24), chart_mat), None, 'root'))

    def press(btn):
        def fn(t):
            d = 0.01 * (math.sin(math.pi * min(1.0, t * 2.0)) if t < 0.5 else 0.0)
            return {btn: {'loc': (0, d, 0)}}
        return fn

    def ring(t):
        a = 0.45 * math.exp(-3.0 * t) * math.sin(TAU * 3 * t)
        return {'bell': {'rot': (0, a, 0)}}

    def still(t):
        return {}
    return {'name': 'trading_terminal', 'dir': DIR, 'budget': BUDGET, 'bones': bones, 'parts': parts,
            'empties': [('screen_center', (0.0, 0.35, DESK_Z + 0.2))],
            'actions': {'idle': (still, 24, True), 'press_buy': (press('btn_buy'), 12, False),
                        'press_sell': (press('btn_sell'), 12, False), 'ring': (ring, 24, False)},
            'view': {'yaw': 150, 'elev': 24, 'action': 'idle', 'human': (1.4, -0.2)}}


# ------------------------------------------------------------------ Kurstafel

def ticker_board():
    mb = K.MB()
    for s in (-1, 1):
        x = s * 1.6
        box(mb, (x, 0, 0.1), (0.5, 0.5, 0.2), 'concrete', 3, bevel=0)
        box(mb, (x, -0.05, 1.55), (0.16, 0.16, 2.9), 'blech_dark', bevel=0)
        W.hazard_bar(mb, (x, -0.05, 0.5), (0.17, 0.17, 0.5), 'Z', n=5)
    # Tafelrahmen 4 x 1 m (z 2.0 .. 3.0), Rueckwand
    box(mb, (0, -0.1, 2.5), (4.0, 0.16, 1.0), 'navy', 2, bevel=0)
    box(mb, (0, 0.0, 2.97), (4.0, 0.06, 0.06), 'gold', bevel=0)
    box(mb, (0, 0.0, 2.03), (4.0, 0.06, 0.06), 'gold', bevel=0)
    for x in (-1.97, 1.97):
        box(mb, (x, 0.0, 2.5), (0.06, 0.06, 1.0), 'gold', bevel=0)
    # Lampen unten am Rahmen
    for x in (-1.2, 0.0, 1.2):
        box(mb, (x, 0.04, 1.96), (0.3, 0.08, 0.04), 'light', bevel=0, emit=True)
    # Schild "WALDBÖRSE" obendrauf (bis 3,5 m)
    box(mb, (0, -0.1, 3.05), (0.1, 0.06, 0.1), 'blech_dark', bevel=0)
    W.sign(mb, 'WALDBÖRSE', (0, 0.0, 3.27), 0.26, '+Y', bg='green', fg=('gold_light',), border='gold', pad=0.06)
    # Kabel zur Seite
    W.pipe(mb, [(1.6, -0.15, 2.1), (1.6, -0.15, 0.3), (1.6, -0.15, 0.25)], 0.03, 'black', sides=4, cap=False)
    disp_mat = lambda: _tex_material('ticker_display', 'ticker_display', 16, 4, _display_painter)  # noqa: E731
    parts = [('ticker_board_body', mb, None),
             ('display', screen_quad('display', (0, -0.019 + 0.0005, 2.5), (3.86, 0.88), disp_mat), None)]
    return {'name': 'ticker_board', 'dir': DIR, 'budget': BUDGET, 'parts': parts,
            'view': {'yaw': 150, 'elev': 16, 'human': (2.4, 0.4)}}


# ------------------------------------------------------------------ Bronze-Skulpturen

def bronze(n, k=0):
    return C(BRONZE[(k + (1 if n.z > 0.5 else 0) + (2 if n.z < -0.5 else 0)) % len(BRONZE)])


def plinth(mb, word):
    """Steinsockel 1,5 x 0,8 x 0,35 mit Messingschild vorn."""
    box(mb, (0, 0, 0.04), (1.5, 0.8, 0.08), 'concrete', 2, bevel=0)
    box(mb, (0, 0, 0.215), (1.4, 0.7, 0.27), 'concrete', 4, bevel=0)
    box(mb, (0, 0, 0.36), (1.44, 0.74, 0.02), 'concrete', 5, bevel=0)
    W.sign(mb, word, (0, 0.352, 0.215), 0.09, '+Y', bg='gold', fg=('black',), border='gold_dark', pad=0.04,
           depth=0.002)


def tube(mb, pts, radii, sides=7, k=0):
    K.add_tube(mb, pts, radii, sides, lambda kk, i: C(BRONZE[(kk // 2 + i + k) % 3]),
               cap_cell=C(BRONZE[1]), cap_start_cell=C(BRONZE[2]))


def bull_stump():
    mb = K.MB()
    plinth(mb, 'WACHSTUM')
    n0 = len(mb.v)
    Z0 = 0.37
    # Rumpf: Stumpf schraeg nach vorn gesenkt (Kopf = Schnittflaeche vorn unten mit Jahresringen)
    back = Vector((0, -0.35, Z0 + 0.55))
    front = Vector((0, 0.18, Z0 + 0.38))
    tube(mb, [back, back.lerp(front, 0.5) + Vector((0, 0, 0.06)), front], [0.27, 0.25, 0.22], sides=9)
    # Schnittflaeche (Kopf) mit Ringen
    d = (front - back).normalized()
    head = front + d * 0.06
    W.lathe(mb, W.axis_M(front, d), [(0.22, 0), (0.2, 0.05), (0, 0.06)], 9,
            [C('copper_light'), C('gold_light')])
    for r in (0.06, 0.12, 0.17):
        W.lathe(mb, W.axis_M(front + d * (0.061 - r * 0.05), d), [(r + 0.008, 0), (r, 0.004)], 9, C('gold_dark'))
    # Hoerner: zwei Aeste, seitlich heraus und nach vorn oben gebogen
    for s in (-1, 1):
        a = front + Vector((s * 0.16, -0.05, 0.12))
        tube(mb, [a, a + Vector((s * 0.2, 0.05, 0.08)), a + Vector((s * 0.28, 0.2, 0.2)),
                  a + Vector((s * 0.24, 0.34, 0.3))], [0.06, 0.045, 0.03, 0.012], sides=6, k=s)
    # Beine = Wurzeln: vorn gestreckt (angreifend), hinten gestemmt
    for s in (-1, 1):
        for p0, p1, p2 in (((s * 0.12, 0.08, Z0 + 0.3), (s * 0.2, 0.25, Z0 + 0.12), (s * 0.24, 0.32, Z0)),
                           ((s * 0.13, -0.38, Z0 + 0.38), (s * 0.22, -0.5, Z0 + 0.15), (s * 0.27, -0.62, Z0))):
            tube(mb, [p0, p1, p2], [0.08, 0.06, 0.05], sides=6, k=1)
            K.add_shape(mb, K.OCTA, p2, (0.07, 0.09, 0.025), None, lambda n: C('gold_dark'), smooth=False)
    # Schwanz: duenne Wurzel hinten, peitschend
    t0 = back + Vector((0, -0.2, 0.05))
    tube(mb, [back - Vector((0, 0.15, 0)), t0, t0 + Vector((0.12, -0.12, 0.15)), t0 + Vector((0.05, -0.18, 0.3))],
         [0.04, 0.03, 0.02, 0.008], sides=5)
    # Rinde: Laengsleisten
    for k in range(5):
        a = TAU * k / 5 + 0.3
        off = Vector((math.cos(a) * 0.255, 0, math.sin(a) * 0.255))
        W.beam(mb, back + off * 0.98, front + off * 0.86, 0.04, 0.02, 'gold_dark', 3)
    # Staubwolke am Vorderhuf (Angriff!): kleine Bronze-Klumpen
    for k, (x, y) in enumerate(((0.32, 0.36), (0.38, 0.28), (-0.35, 0.33))):
        K.add_shape(mb, K.ico(0), (x, y, Z0 + 0.04), (0.05, 0.05, 0.04), None, lambda n: C('copper'), smooth=False)
    # Skulptur steht laengs auf dem Sockel: im Profil zur Front, Kopf nach +X
    for i in range(n0, len(mb.v)):
        v = mb.v[i]
        mb.v[i] = Vector((v.y + 0.13, -v.x * 0.82, v.z))
    return {'name': 'bull_stump', 'dir': DIR, 'budget': BUDGET, 'parts': [('bull_stump', mb, None)],
            'footprint': (-0.75, 0.75, -0.4, 0.4), 'view': {'yaw': 140, 'elev': 18, 'human': (1.2, -0.2)}}


def bear_log():
    mb = K.MB()
    plinth(mb, 'KORREKTUR')
    n0 = len(mb.v)
    Z0 = 0.37
    # Rumpf: liegender Stamm entlang X, Kopf rechts (+X), leicht durchgesackt
    R = 0.22
    p0, p1, p2 = Vector((-0.55, -0.02, Z0 + R)), Vector((-0.05, 0.0, Z0 + R - 0.02)), Vector((0.38, 0.0, Z0 + R - 0.03))
    tube(mb, [p0, p1, p2], [0.2, R, 0.19], sides=9)
    # Hinterteil: Schnittflaeche mit Ringen
    W.lathe(mb, W.axis_M(p0, (-1, 0, 0)), [(0.2, 0), (0, 0.02)], 9, C('copper_light'))
    for r in (0.07, 0.14):
        W.lathe(mb, W.axis_M(p0 + Vector((-0.0205 + r * 0.1, 0, 0)), (-1, 0, 0)), [(r + 0.008, 0), (r, 0.004)], 9,
                C('gold_dark'))
    # Kopf auf den Vorderpfoten abgelegt: Astknoten-Kugel, Schnauze, Ohren, geschlossene Augen
    hc = Vector((0.55, 0.06, Z0 + 0.15))
    K.add_shape(mb, K.ico(1), hc, (0.17, 0.15, 0.13), None, lambda n: bronze(n), smooth=False)
    tube(mb, [hc + Vector((0.1, 0.0, -0.01)), hc + Vector((0.24, 0.02, -0.04))], [0.08, 0.055], sides=7)
    K.add_shape(mb, K.OCTA, hc + Vector((0.255, 0.02, -0.03)), (0.025, 0.03, 0.022), None, lambda n: C('black'),
                smooth=False)
    for s in (-1, 1):
        K.add_shape(mb, K.ico(0), hc + Vector((-0.04, s * 0.1, 0.12)), (0.05, 0.03, 0.05), None,
                    lambda n: C('gold_dark'), smooth=False)
        box(mb, tuple(hc + Vector((0.11, s * 0.075, 0.05))), (0.05, 0.01, 0.008), 'black', bevel=0,
            rot=s * 0.25)
    # Pfoten: kurze Aststummel vorn (unter dem Kopf) und hinten
    for x, y in ((0.48, 0.2), (0.6, -0.1), (-0.35, 0.18), (-0.35, -0.2)):
        tube(mb, [Vector((x - 0.08, y * 0.6, Z0 + 0.12)), Vector((x + 0.08, y, Z0 + 0.05))], [0.07, 0.06], sides=6)
        K.add_shape(mb, K.OCTA, (x + 0.11, y, Z0 + 0.04), (0.05, 0.05, 0.03), None, lambda n: C('gold_dark'),
                    smooth=False)
    # Rinden-Leisten und ein kleiner Ast als Stummelschwanz
    for k in range(4):
        a = TAU * k / 4 + 0.6
        off = Vector((0, math.cos(a) * R, math.sin(a) * R))
        W.beam(mb, p0 + off * 0.96, p2 + off * 0.85, 0.04, 0.02, 'gold_dark', 3)
    tube(mb, [p0 + Vector((0.02, 0, 0.1)), p0 + Vector((-0.1, 0, 0.2))], [0.03, 0.012], sides=5)
    # Schlaf-Zeichen: drei kleine Bronze-Kugeln aufsteigend (kein Text)
    for k in range(3):
        K.add_shape(mb, K.ico(0), tuple(hc + Vector((0.05 + 0.05 * k, -0.05, 0.22 + 0.11 * k))),
                    (0.025 + 0.01 * k,) * 3, None, lambda n: C('copper_light'), smooth=False)
    for i in range(n0, len(mb.v)):
        v = mb.v[i]
        mb.v[i] = Vector(((v.x - 0.04) * 0.9, v.y * 0.95, Z0 + (v.z - Z0) * 0.95))
    return {'name': 'bear_log', 'dir': DIR, 'budget': BUDGET, 'parts': [('bear_log', mb, None)],
            'footprint': (-0.75, 0.75, -0.4, 0.4), 'view': {'yaw': 145, 'elev': 18, 'human': (1.2, -0.2)}}


BUILDERS = [trading_terminal, ticker_board, bull_stump, bear_log]

if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all(BUILDERS, DIR, 'bourse', cols=4, argv=_args)
    print('DONE')
