"""KAHLSCHLAG – Paket H: Rohstoffe und Fernversorgung (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_supply.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/power/{coal_mine,oil_pump,node_marker,grid_panel}.glb (+ _far),
assets/models/vehicles/tanker_truck.glb (+ _far), Einzelvorschauen docs/art/werk/<dir>/<id>.png und
den Bogen docs/art/preview_werk_supply.png. manifest.json je Ordner wird ergaenzt (nicht ersetzt).

Konventionen wie Paket A/F: Meter, Front = +Y (Godot -Z), Ursprung unten mittig, 2-m-Raster.
coal_mine   6x6 Felder (12 x 12 m). Abbaukante hinten (zwei Erdterrassen, Kohleschicht sichtbar), Bagger auf
            dem Grubenboden, Schaufelrad "bucket_wheel" (work: 1 Umdrehung / 2 s), Abwurfband zur Verladestelle
            vorn rechts (Empty "truck_load" am Boden unter dem Schuettrohr, Lkw faehrt entlang X durch).
            Kohlehaufen coal_heap_1..3 (Fuellstufen, je eine einblenden), Schilder sign_probe "PROBEBOHRUNG" und
            sign_legal "TAGEBAU – GENEHMIGT" am selben Pfosten (je Stufe eins einblenden).
oil_pump    2x3 Felder (4 x 6 m). Pferdekopfpumpe: "walking_beam" nickt, "crank" dreht (work: Schleife 3 s = 72
            Frames), Fackel "flare" flackert, Empty "fx" an der Flammenspitze, Abfuellarm mit Empty "truck_load".
node_marker 1 x 1 m, 2,5 m hoch: Pflock mit Warnband, Bohrgestaenge, Schild "ERKUNDUNG", Pfeil nach unten.
grid_panel  1x1 Feld (2 x 2 m), 2,2 m hoch: Schaltschrank, Rundinstrument mit Zeiger "needle" (Ursprung auf der
            Zeigerachse, Achse = lokales Y, Drehung per Code), Lampen lamp_green/lamp_yellow/lamp_red, "NETZLAST".
tanker_truck ca. 8,0 x 2,5 x 3,2 m: Fahrerhaus + Tankaufbau, Raeder wheel_* (Ursprung auf der Achse,
            Achse = lokales X), Empty "hose" am Abgabestutzen hinten rechts, Warntafel ohne Zahl.
            Actions drive (Raeder drehen, 1 s) und idle.
"""

import math
import os
import random
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402
import werk_power as P  # noqa: E402

importlib.reload(W)
importlib.reload(P)
K, KK, C, box = W.K, W.KK, W.C, W.box
Z = W.BELT_Z


def _beam(mb, a, b, w, dpt, name, base=3, x_hint=(1, 0, 0)):
    """Wie W.beam (Kantholz von a nach b); lokale Kopie, damit eine Zwischenversion von werk_common
    (Variable d doppelt belegt) den Bau nicht abbricht."""
    a, b = Vector(a), Vector(b)
    ax = (b - a).normalized()
    if abs(ax.dot(Vector(x_hint).normalized())) > 0.99:
        x_hint = (0, 0, 1) if abs(ax.z) < 0.9 else (0, 1, 0)
    Mx = K.frame_matrix((a + b) / 2, b - a, x_hint)
    KK.box_m(mb, Mx, (w, (b - a).length, dpt), name, base, bevel=0)


W.beam = _beam
TAU = 2 * math.pi
LOOP = W.LOOP


def still(t):
    return {}


def far_spec(name, mb, d='power', budget=200):
    return {'name': name, 'dir': d, 'budget': (0, budget), 'parts': [(name, mb, None, None)],
            'view': {'markers': False, 'grid': False}}


def layered_step(mb, y_top, y_bot, z0, z1, layers, x0=-6.0, x1=6.0):
    """Erdterrasse: Profil in YZ (hinten bis y=-6 voll, vorn Boeschung von y_bot (z0) nach y_top (z1)),
    entlang X extrudiert. layers: [(anteil_bis, farbe), ...] von unten nach oben."""
    def y_at(z):
        return y_bot + (y_top - y_bot) * (z - z0) / (z1 - z0)
    a = 0.0
    for frac, col in layers:
        za, zb = z0 + (z1 - z0) * a, z0 + (z1 - z0) * frac
        poly = [(x0, -6.0, za), (x0, y_at(za), za), (x0, y_at(zb), zb), (x0, -6.0, zb)]
        W.prism(mb, poly, (x1 - x0, 0, 0), col)
        a = frac


# ------------------------------------------------------------------ H1 Tagebau

def coal_mine():
    mb = K.MB()
    # Grubenboden (Schotter) mit Fahrspur
    box(mb, (0, 0, 0.05), (12.0, 12.0, 0.1), 'soil_dark', bevel=0)
    box(mb, (0.0, 4.6, 0.11), (11.98, 2.4, 0.02), 'asphalt', 2, bevel=0)
    # Zwei Abbauterrassen mit sichtbarer Kohleschicht
    layered_step(mb, 0.2, 1.4, 0.1, 2.4, [(0.35, 'soil'), (0.75, 'coal'), (0.9, 'soil'), (1.0, 'soil_dark')])
    layered_step(mb, -2.6, -1.6, 2.4, 5.0, [(0.3, 'soil'), (0.6, 'coal'), (0.92, 'soil'), (1.0, 'grass')])
    # Kohleglanz-Brocken an der Abbaukante
    P.lumps(mb, -2.2, 1.5, 1.6, 0.25, 6, 7, z=0.1, col='coal_light', size=0.22)
    # --- Schaufelradbagger
    ex, ey = -2.2, 3.7
    for s in (-1, 1):
        box(mb, (ex + s * 0.95, ey, 0.45), (0.7, 3.0, 0.7), 'tire', bevel=0)
        for k in range(7):
            box(mb, (ex + s * 0.95, ey - 1.35 + k * 0.45, 0.81), (0.72, 0.12, 0.04), 'rubber', bevel=0)
        for y in (ey - 1.2, ey + 1.2):
            W.cylinder(mb, (ex + s * 0.95 - 0.37, y, 0.45), (ex + s * 0.95 + 0.37, y, 0.45), 0.33, 8, 'steel', 2)
    box(mb, (ex, ey, 0.75), (1.3, 2.2, 0.4), 'blech_dark', bevel=0)
    W.cylinder(mb, (ex, ey, 0.95), (ex, ey, 1.15), 1.05, 12, 'orange')
    box(mb, (ex, ey + 0.4, 1.9), (2.1, 2.2, 1.5), 'signal', 3, bevel=0)
    for k in range(4):
        box(mb, (ex + 1.06, ey - 0.2 + k * 0.4, 1.9), (0.02, 0.12, 1.2), 'blech_dark', bevel=0)
    box(mb, (ex - 0.6, ey - 0.75, 2.45), (0.8, 0.7, 0.9), 'signal', 4, bevel=0)      # Kabine
    box(mb, (ex - 0.6, ey - 1.11, 2.55), (0.7, 0.02, 0.5), 'glass_dark', bevel=0)
    box(mb, (ex - 1.01, ey - 0.75, 2.55), (0.02, 0.6, 0.5), 'glass_dark', bevel=0)
    W.lamp(mb, (ex + 0.6, ey + 0.4, 2.65))
    # Gegengewichtsausleger nach hinten (+Y)
    W.beam(mb, (ex, ey + 1.3, 2.4), (ex, ey + 2.05, 3.2), 0.5, 0.4, 'signal', 2, x_hint=(1, 0, 0))
    box(mb, (ex, ey + 2.05, 3.0), (1.2, 0.5, 0.9), 'concrete', 2, bevel=0)
    # Pylon + Abspannseile
    top = Vector((ex, ey + 0.4, 6.2))
    for s in (-1, 1):
        W.beam(mb, (ex + s * 0.8, ey + 0.4, 2.65), top, 0.18, 0.18, 'signal', 4, x_hint=(0, 1, 0))
    hub = Vector((ex, 1.95, 2.3))
    W.beam(mb, top, hub + Vector((0, 0.6, 0.6)), 0.05, 0.05, 'steel', 1)
    W.beam(mb, top, Vector((ex, ey + 2.1, 3.45)), 0.05, 0.05, 'steel', 1)
    # Schaufelradausleger (Fachwerk-Optik: zwei Gurte + Streben) mit Band
    a = Vector((ex, ey - 0.6, 2.5))
    b = hub + Vector((0, 0.35, 0.2))
    for s in (-1, 1):
        W.beam(mb, a + Vector((s * 0.35, 0, 0)), b + Vector((s * 0.35, 0, 0)), 0.1, 0.16, 'signal', 3)
    for k in range(4):
        p = a.lerp(b, 0.12 + 0.25 * k)
        box(mb, (p.x, p.y, p.z), (0.75, 0.06, 0.06), 'signal', 2, bevel=0)
    W.beam(mb, a + Vector((0, 0, 0.12)), b + Vector((0, 0, 0.12)), 0.55, 0.04, 'belt_rubber')
    W.cylinder(mb, hub - Vector((0.55, 0, 0)), hub + Vector((0.55, 0, 0)), 0.12, 6, 'steel', 3)
    # Abwurfband vom Bagger zur Verladestelle (vorn rechts)
    vx, vy = 3.6, 4.6
    c0, c1 = Vector((ex + 1.05, ey + 0.6, 2.4)), Vector((vx - 0.9, vy, 5.4))
    W.beam(mb, c0, c1, 0.7, 0.3, 'blech', 3, x_hint=(0, 0, 1))
    W.beam(mb, c0 + Vector((0, 0, 0.17)), c1 + Vector((0, 0, 0.17)), 0.55, 0.04, 'belt_rubber', x_hint=(0, 0, 1))
    mid = c0.lerp(c1, 0.55)
    for s in (-1, 1):
        W.beam(mb, (mid.x + s * 0.4, mid.y, 0.1), (mid.x + s * 0.2, mid.y, mid.z - 0.15), 0.14, 0.14, 'blech_dark')
    # Verladestelle: Bunker auf vier Stuetzen, Schuettrohr, Lkw faehrt entlang X darunter durch
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(mb, (vx + sx * 1.3, vy + sy * 0.9, 2.45), (0.22, 0.22, 4.7), 'blech_dark', bevel=0)
            W.hazard_bar(mb, (vx + sx * 1.3, vy + sy * 0.9, 0.7), (0.23, 0.23, 1.1), 'Z', n=6)
    box(mb, (vx, vy, 4.85), (3.0, 2.1, 0.12), 'steel', 2, bevel=0)
    box(mb, (vx, vy, 5.55), (2.2, 1.7, 1.3), 'blech', bevel=0)
    box(mb, (vx, vy, 6.24), (2.3, 1.8, 0.08), 'orange', bevel=0)
    W.cylinder(mb, (vx, vy, 4.8), (vx, vy, 3.7), 0.6, 4, 'blech', 2, r2=0.25, cap=False)
    W.cylinder(mb, (vx, vy, 3.7), (vx, vy, 3.3), 0.25, 6, 'orange')
    for k in range(6):
        box(mb, (vx + 1.55, vy - 0.9, 0.6 + k * 0.75), (0.04, 0.4, 0.03), 'steel', 2, bevel=0)
    W.lamp(mb, (vx + 1.0, vy + 0.7, 6.28))
    # Schilder-Pfosten vorn links (Schilder selbst = eigene Objekte)
    sx_, sy_ = -4.6, 5.5
    for s in (-1, 1):
        box(mb, (sx_ + s * 0.9, sy_, 1.0), (0.1, 0.1, 1.9), 'wood_dark', 3, bevel=0)
    sp = K.MB()
    W.sign(sp, 'PROBEBOHRUNG', (sx_, sy_ + 0.06, 1.55), 0.16, '+Y', bg='white', fg=('navy', 2), border='orange')
    sl = K.MB()
    W.sign(sl, None, (sx_, sy_ + 0.06, 1.55), 0.15, '+Y', bg='white', fg=('navy', 2), border='green',
           lines=['TAGEBAU –', 'GENEHMIGT'])
    # Kohlehaufen in drei Fuellstufen (vorn Mitte, unter dem Bandende)
    heaps = []
    for i, (h, rx, ry, nl) in enumerate(((0.6, 1.2, 0.9, 2), (1.2, 1.5, 1.1, 3), (1.9, 1.8, 1.25, 4))):
        p = K.MB()
        P.heap(p, 1.2, 2.3, rx, ry, h, 41 + i, sides=10, rings=5)
        P.lumps(p, 1.2, 2.3, rx * 0.95, ry * 0.95, nl, 51 + i, col='coal_light', size=0.14)
        for k in range(len(p.v)):
            p.v[k] = p.v[k] + Vector((0, 0, 0.1))
        heaps.append(('coal_heap_%d' % (i + 1), p, (1.2, 2.3, 0.1), 'root'))
    # Schaufelrad: Kranz + 8 Schaufeln + Speichen, Ebene YZ, Achse X
    wh = K.MB()
    R = 1.25
    W.lathe(wh, W.axis_M(hub - Vector((0.3, 0, 0)), (1, 0, 0)), [(R - 0.1, 0), (R, 0), (R, 0.6), (R - 0.1, 0.6)],
            16, [C('signal', 2), C('signal', 3), C('signal', 4)])
    for k in range(4):
        aa = TAU * k / 8
        d = Vector((0, math.cos(aa), math.sin(aa))) * (R - 0.08)
        W.beam(wh, hub - d, hub + d, 0.08, 0.1, 'signal', 2, x_hint=(1, 0, 0))
    for k in range(8):
        aa = TAU * k / 8
        d = Vector((0, math.cos(aa), math.sin(aa)))
        t = Vector((0, -math.sin(aa), math.cos(aa)))
        c = hub + d * (R + 0.12)
        Mx = K.frame_matrix(c, t, (1, 0, 0))
        KK.box_m(wh, Mx, (0.6, 0.45, 0.32), 'orange', bevel=0)
        KK.box_m(wh, Mx, (0.5, 0.05, 0.22), 'coal', bevel=0, offset=(0, 0.23, 0.0))
        for sx in (-1, 1):
            KK.box_m(wh, Mx, (0.04, 0.08, 0.1), 'steel', 4, bevel=0, offset=(sx * 0.2, 0.26, 0.16))
    piv = tuple(hub)
    bones = [('wheel', piv, (hub.x + 0.4, hub.y, hub.z), 'root')]

    def work(t):
        return {'wheel': {'rot': (0, -TAU * t, 0)}}
    spec = {'name': 'coal_mine', 'dir': 'power', 'budget': (2000, 4000), 'bones': bones,
            'parts': [('coal_mine_body', mb, None, 'root'), ('bucket_wheel', wh, piv, 'wheel'),
                      ('sign_probe', sp, None, 'root'), ('sign_legal', sl, None, 'root')] + heaps,
            'empties': [('truck_load', (vx, vy, 0.0)), ('dump', (vx, vy, 3.3))],
            'actions': {'work': (work, LOOP, True), 'idle': (still, LOOP, True)},
            'footprint': (-6, 6, -6, 6),
            'view': {'human': (6.6, 3.0), 'center': (0, 0, 3.0), 'width': 22.0, 'elev': 28}}
    return [spec, far_spec('coal_mine_far', coal_mine_far())]


def coal_mine_far():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (12.0, 12.0, 0.1), 'soil_dark', bevel=0)
    layered_step(mb, 0.2, 1.4, 0.1, 2.4, [(0.4, 'soil'), (0.8, 'coal'), (1.0, 'soil')])
    layered_step(mb, -2.6, -1.6, 2.4, 5.0, [(0.3, 'soil'), (0.6, 'coal'), (1.0, 'grass')])
    box(mb, (-2.2, 3.9, 1.3), (2.2, 3.0, 2.4), 'signal', bevel=0)
    W.beam(mb, (-2.2, 3.1, 2.5), (-2.2, 2.0, 2.4), 0.8, 0.3, 'signal', 2)
    W.cylinder(mb, (-2.5, 1.95, 2.3), (-1.9, 1.95, 2.3), 1.35, 6, 'orange')
    W.beam(mb, (-1.2, 4.3, 2.4), (2.7, 4.6, 5.4), 0.7, 0.3, 'blech')
    box(mb, (3.6, 4.6, 2.9), (2.8, 2.0, 5.8), 'blech_dark', bevel=0)
    box(mb, (1.2, 2.3, 0.7), (3.0, 2.0, 1.2), 'coal', bevel=0)
    return mb


# ------------------------------------------------------------------ H2 Oelpumpe

OIL_LOOP = 72


def oil_pump():
    mb = K.MB()
    W.plinth(mb, -2, 2, -3, 3, z=0.1, name='concrete', base=3)
    px = -0.7
    # Fundament + Grundrahmen der Pumpe
    box(mb, (px, -0.6, 0.25), (1.0, 4.2, 0.3), 'concrete', 2, bevel=0)
    for s in (-1, 1):
        box(mb, (px + s * 0.35, -0.6, 0.5), (0.12, 4.0, 0.2), 'blech_dark', bevel=0)
    # Samson-Bock (A-Frame)
    pv = Vector((px, -0.3, 2.9))
    for s in (-1, 1):
        for dy in (-0.7, 0.7):
            W.beam(mb, (px + s * 0.4, -0.3 + dy, 0.6), (px + s * 0.12, pv.y, pv.z - 0.12), 0.1, 0.1, 'blech', 2)
    box(mb, (px, pv.y, pv.z - 0.1), (0.4, 0.3, 0.12), 'blech_dark', bevel=0)
    # Getriebe + Motor hinten
    box(mb, (px, -2.25, 1.0), (0.7, 0.9, 0.9), 'blech', bevel=0)
    W.cylinder(mb, (px - 0.4, -2.25, 1.05), (px + 0.4, -2.25, 1.05), 0.12, 6, 'steel', 3)
    box(mb, (px, -2.75, 0.75), (0.5, 0.4, 0.4), 'blech_dark', bevel=0)
    W.cylinder(mb, (px, -2.6, 0.75), (px, -2.95, 0.75), 0.18, 8, 'orange')
    # Bohrlochkopf vorn mit Steigrohr, Ventilkreuz
    wy = 1.7
    W.cylinder(mb, (px, wy, 0.1), (px, wy, 0.9), 0.18, 8, 'steel', 2)
    W.cylinder(mb, (px - 0.35, wy, 0.6), (px + 0.35, wy, 0.6), 0.07, 6, 'steel', 3)
    for s in (-1, 1):
        W.cylinder(mb, (px + s * 0.38, wy, 0.75), (px + s * 0.38, wy, 0.95), 0.09, 6, 'red')
    W.pipe(mb, [(px + 0.35, wy, 0.6), (1.0, wy, 0.6), (1.0, wy, 0.3), (1.0, 0.8, 0.3)], 0.06, 'oil', sides=5)
    # Zwei Tanks rechts
    for ty in (-0.2, 0.9):
        W.lathe(mb, (1.15, ty, 0.1), [(0, 0), (0.5, 0), (0.5, 1.9), (0.42, 2.05), (0, 2.12)], 10,
                [C('steel', 2), C('blech_light'), C('steel', 4), C('steel', 5)])
        W.lathe(mb, (1.15, ty, 0.1), [(0.505, 1.4), (0.505, 1.55)], 10, C('orange'))
        # Steigleiter + Gelaenderring oben + Fuellstandsanzeige
        for k in range(6):
            box(mb, (1.15 - 0.53, ty, 0.4 + k * 0.3), (0.04, 0.3, 0.03), 'steel', 3, bevel=0)
        for s in (-1, 1):
            box(mb, (1.15 - 0.53, ty + s * 0.15, 1.3), (0.03, 0.03, 2.2), 'steel', 2, bevel=0)
        W.lathe(mb, (1.15, ty, 2.45), [(0.48, 0), (0.48, 0.04)], 10, C('signal', 4))
        for k in range(4):
            a = TAU * k / 4 + 0.4
            box(mb, (1.15 + math.cos(a) * 0.46, ty + math.sin(a) * 0.46, 2.33), (0.03, 0.03, 0.3), 'signal', 3,
                bevel=0)
        box(mb, (1.15 + 0.5, ty, 1.0), (0.03, 0.06, 1.2), 'white', bevel=0)
        box(mb, (1.15 + 0.52, ty, 0.75), (0.02, 0.07, 0.5), 'oil', bevel=0)
    # Auffangwanne um die Tanks (niedrige Betonmauer)
    for y in (-0.85, 1.55):
        box(mb, (1.2, y, 0.3), (1.4, 0.12, 0.4), 'concrete', 2, bevel=0)
    for x in (0.55, 1.85):
        box(mb, (x, 0.35, 0.3), (0.12, 2.4, 0.4), 'concrete', 2, bevel=0)
    # Rohrbruecke vom Bohrlochkopf zu den Tanks
    for y in (1.1, 1.5):
        for x in (0.25, 0.6):
            box(mb, (x, y, 0.55), (0.06, 0.06, 0.9), 'blech_dark', bevel=0)
        box(mb, (0.42, y, 1.0), (0.45, 0.08, 0.06), 'blech_dark', bevel=0)
    W.pipe(mb, [(1.15, -0.2, 2.05), (1.15, 0.9, 2.05)], 0.05, 'steel', 3, sides=5)
    # Abfuellstation: Ladearm zum Lkw (rechts, x = +2)
    box(mb, (1.6, 2.2, 0.9), (0.3, 0.3, 1.6), 'blech_dark', bevel=0)
    W.pipe(mb, [(1.15, 0.9, 0.4), (1.6, 1.8, 0.4), (1.6, 2.2, 1.6), (1.8, 2.2, 1.6), (1.8, 2.2, 1.4)], 0.07,
           'orange', sides=6)
    W.cylinder(mb, (1.8, 2.2, 1.4), (1.8, 2.2, 1.25), 0.1, 6, 'black')
    box(mb, (1.6, 2.5, 0.5), (0.3, 0.2, 0.6), 'signal', 3, bevel=0)
    W.hazard_bar(mb, (1.6, 2.2, 0.15), (0.8, 0.8, 0.02), 'X', n=6)
    # Fackelmast hinten rechts mit Abspannung
    fx_, fy_, fh = 1.3, -2.3, 6.0
    W.cylinder(mb, (fx_, fy_, 0.1), (fx_, fy_, fh), 0.12, 6, 'steel', 2, cap=False)
    for z in (1.5, 3.0, 4.5):
        W.cylinder(mb, (fx_, fy_, z), (fx_, fy_, z + 0.3), 0.13, 6, 'stripe_red', cap=False)
    W.cylinder(mb, (fx_, fy_, fh), (fx_, fy_, fh + 0.25), 0.18, 6, 'soot')
    for a in (0.5, 2.6, 4.4):
        W.beam(mb, (fx_, fy_, fh * 0.75), (fx_ + math.cos(a) * 0.65, fy_ + math.sin(a) * 0.65, 0.1), 0.03, 0.03,
               'steel', 1)
    W.pipe(mb, [(1.15, -0.2, 2.05), (1.15, -1.6, 2.05), (fx_, fy_ + 0.12, 2.05)], 0.05, 'steel', 3, sides=5)
    # Schild an einem Gelaenderzaun vorn links
    box(mb, (-1.25, 2.85, 0.6), (1.4, 0.06, 0.06), 'signal', 3, bevel=0)
    for x in (-1.9, -0.6):
        box(mb, (x, 2.85, 0.55), (0.07, 0.07, 0.9), 'signal', 3, bevel=0)
    W.sign(mb, None, (-1.25, 2.9, 1.25), 0.075, '+Y', bg='white', fg=('navy', 2), border='orange',
           lines=['BEGLEITGAS', 'WIRD THERMISCH', 'ENTSORGT'])
    W.lamp(mb, (1.6, 2.2, 1.72))
    # --- bewegte Teile
    beam = K.MB()
    L_front, L_back = 1.9, 1.5
    box(beam, (px, pv.y + (L_front - L_back) / 2, pv.z + 0.15), (0.22, L_front + L_back, 0.3), 'orange', bevel=0)
    W.cylinder(beam, (px - 0.2, pv.y, pv.z), (px + 0.2, pv.y, pv.z), 0.1, 6, 'steel', 3)
    # Pferdekopf vorn (gebogenes Blech, Prisma)
    hy = pv.y + L_front
    head = [(px - 0.18, hy - 0.1, pv.z - 0.7), (px - 0.18, hy + 0.15, pv.z - 0.6), (px - 0.18, hy + 0.32, pv.z - 0.15),
            (px - 0.18, hy + 0.3, pv.z + 0.35), (px - 0.18, hy + 0.1, pv.z + 0.55), (px - 0.18, hy - 0.1, pv.z + 0.4)]
    W.prism(beam, head, (0.36, 0, 0), 'orange', 4)
    W.cylinder(beam, (px, hy + 0.25, pv.z - 0.6), (px, hy + 0.25, 1.0), 0.02, 4, 'black', cap=False)   # Seil
    W.cylinder(beam, (px, hy + 0.25, 1.0), (px, hy + 0.25, 0.85), 0.04, 6, 'steel', 4)
    # Querbalken hinten + Pleuel
    by = pv.y - L_back
    box(beam, (px, by, pv.z + 0.05), (0.9, 0.2, 0.18), 'orange', 2, bevel=0)
    for s in (-1, 1):
        W.beam(beam, (px + s * 0.42, by, pv.z), (px + s * 0.42, by + 0.15, 1.35), 0.07, 0.07, 'blech_dark')
    crank = K.MB()
    cc = Vector((px, -2.25, 1.05))
    for s in (-1, 1):
        W.beam(crank, cc + Vector((s * 0.45, 0, 0)), cc + Vector((s * 0.45, 0.0, -0.75)), 0.08, 0.3, 'blech_dark',
               x_hint=(1, 0, 0))
        Mx = Matrix.Translation(cc + Vector((s * 0.45, 0, -0.65)))
        KK.box_m(crank, Mx, (0.1, 0.75, 0.4), 'stripe_red', bevel=0)
        W.cylinder(crank, cc + Vector((s * 0.45, 0, 0.3)), cc + Vector((s * 0.5, 0, 0.3)), 0.05, 6, 'steel', 4)
    fl_c = Vector((fx_, fy_, fh + 0.25))
    flame = P.flame_mb(tuple(fl_c), 0.28, 1.3)
    bones = [('walking_beam', tuple(pv), (pv.x + 0.4, pv.y, pv.z), 'root'),
             ('crank', tuple(cc), (cc.x + 0.4, cc.y, cc.z), 'root'),
             ('flare', tuple(fl_c), (fl_c.x, fl_c.y, fl_c.z + 0.4), 'root')]

    def work(t):
        f = P.flicker(t * 1.5, 1.4)
        return {'walking_beam': {'rot': (0, 0.22 * math.sin(TAU * t), 0)},
                'crank': {'rot': (0, -TAU * t, 0)},
                'flare': {'scale': (1.0 + 0.1 * math.sin(TAU * 7 * t), f, 1.0 + 0.08 * math.sin(TAU * 5 * t + 1))}}

    def idle(t):
        f = P.flicker(t, 0.6)
        return {'flare': {'scale': (0.6, 0.55 * f, 0.6)}}
    spec = {'name': 'oil_pump', 'dir': 'power', 'budget': (2000, 4000), 'bones': bones,
            'parts': [('oil_pump_body', mb, None, 'root'), ('walking_beam', beam, tuple(pv), 'walking_beam'),
                      ('crank', crank, tuple(cc), 'crank'), ('flare', flame, tuple(fl_c), 'flare')],
            'empties': [('fx', (fx_, fy_, fh + 1.6), 'flare'), ('truck_load', (1.8, 2.2, 1.25))],
            'actions': {'work': (work, OIL_LOOP, True), 'idle': (idle, OIL_LOOP, True)},
            'footprint': (-2, 2, -3, 3), 'view': {'human': (2.6, 0.5), 'center': (0, 0, 2.8), 'width': 11.0}}
    return [spec, far_spec('oil_pump_far', oil_pump_far())]


def oil_pump_far():
    mb = K.MB()
    box(mb, (0, 0, 0.05), (3.9, 5.9, 0.1), 'concrete', bevel=0)
    box(mb, (-0.7, -0.6, 0.35), (0.8, 4.0, 0.5), 'blech_dark', bevel=0)
    W.beam(mb, (-0.7, -0.3, 0.6), (-0.7, -0.3, 2.9), 0.3, 0.8, 'blech')
    box(mb, (-0.7, -0.1, 3.0), (0.25, 3.4, 0.35), 'orange', bevel=0)
    box(mb, (-0.7, 1.7, 2.6), (0.3, 0.4, 1.0), 'orange', bevel=0)
    for ty in (-0.2, 0.9):
        W.cylinder(mb, (1.15, ty, 0.1), (1.15, ty, 2.2), 0.5, 6, 'blech_light')
    W.cylinder(mb, (1.3, -2.3, 0.1), (1.3, -2.3, 6.3), 0.14, 4, 'steel')
    W.cylinder(mb, (1.3, -2.3, 6.3), (1.3, -2.3, 7.3), 0.3, 4, 'flame', r2=0.02)
    return mb


# ------------------------------------------------------------------ H3 Erkundungsschild

def node_marker():
    mb = K.MB()
    # Pflock mit Warnband (rot-weisse Ringe)
    W.cylinder(mb, (0.0, 0.1, 0.0), (0.0, 0.1, 2.0), 0.05, 5, 'wood_light')
    for k in range(4):
        W.cylinder(mb, (0, 0.1, 1.3 + k * 0.14), (0, 0.1, 1.37 + k * 0.14), 0.056, 5,
                   'stripe_red' if k % 2 == 0 else 'stripe_white', cap=False)
    # flatterndes Bandende
    W.beam(mb, (0.05, 0.1, 1.72), (0.4, 0.2, 1.5), 0.06, 0.005, 'stripe_red', x_hint=(0, 0, 1))
    # Schild "ERKUNDUNG" am Pflock
    W.sign(mb, 'ERKUNDUNG', (0.0, 0.16, 2.2), 0.065, '+Y', bg='signal', fg=('black',), pad=0.05, depth=0.03)
    # Pfeil nach unten (Prisma) unter dem Schild
    arrow = [(-0.08, 0.16, 1.98), (0.08, 0.16, 1.98), (0.08, 0.16, 1.85), (0.15, 0.16, 1.85), (0.0, 0.16, 1.68),
             (-0.15, 0.16, 1.85), (-0.08, 0.16, 1.85)]
    W.prism(mb, arrow, (0, 0.025, 0), 'red')
    # kleines Bohrgestaenge (Dreibein + Gestaenge + Muffe)
    bx, by = -0.25, -0.2
    for a in (0.3, 2.4, 4.4):
        W.beam(mb, (bx + math.cos(a) * 0.22, by + math.sin(a) * 0.22, 0.0), (bx, by, 1.1), 0.03, 0.03, 'steel', 2)
    W.cylinder(mb, (bx, by, 1.2), (bx, by, -0.0), 0.022, 4, 'orange', cap=False)
    W.cylinder(mb, (bx, by, 0.9), (bx, by, 1.0), 0.04, 6, 'steel', 4)
    return {'name': 'node_marker', 'dir': 'power', 'budget': (0, 400), 'parts': [('node_marker', mb, None, None)],
            'footprint': (-0.5, 0.5, -0.5, 0.5), 'view': {'human': (1.0, 0.0), 'markers': False, 'grid': False}}


# ------------------------------------------------------------------ H5 Netzleitstand

def grid_panel():
    mb = K.MB()
    W.plinth(mb, -1, 1, -1, 1, z=0.1, name='concrete', base=3)
    cx0, cx1, cy0, cy1, ch = -0.8, 0.8, -0.45, 0.15, 1.95
    W.panel_box(mb, (0, (cy0 + cy1) / 2, 0.1 + ch / 2), (cx1 - cx0, cy1 - cy0, ch), 'blech', axis_faces=('+Y',))
    box(mb, (0, (cy0 + cy1) / 2, 0.1 + ch + 0.04), (cx1 - cx0 + 0.1, cy1 - cy0 + 0.12, 0.08), 'blech_dark', bevel=0)
    # Vordach
    W.beam(mb, (-0.85, cy0, 2.12), (-0.85, 0.7, 2.05), 0.06, 0.06, 'blech_dark')
    W.beam(mb, (0.85, cy0, 2.12), (0.85, 0.7, 2.05), 0.06, 0.06, 'blech_dark')
    box(mb, (0, 0.15, 2.15), (1.8, 1.2, 0.06), 'blech_light', bevel=0)
    # Schild NETZLAST
    W.sign(mb, 'NETZLAST', (0, cy1 + 0.01, 1.72), 0.1, '+Y', bg='white', fg=('navy', 2), border='orange')
    # Rundinstrument (Gehaeuse, Skala gruen/gelb/rot als Segmente)
    gc = Vector((-0.15, cy1, 1.12))
    W.lathe(mb, W.axis_M(gc, (0, 1, 0)), [(0, 0), (0.36, 0), (0.36, 0.07), (0.3, 0.08), (0, 0.06)], 16,
            [C('blech_dark'), C('steel', 4), C('steel', 4), C('white')])
    for k in range(11):
        a = math.radians(225 - 27 * k)
        col = 'green' if k < 6 else ('signal' if k < 9 else 'red')
        d = Vector((math.cos(a), 0, math.sin(a)))
        Mx = K.frame_matrix(gc + Vector((0, 0.065, 0)) + d * 0.24, (0, 1, 0), (d.x, 0, d.z))
        KK.box_m(mb, Mx, (0.07, 0.01, 0.02 if k % 5 else 0.035), col, 4 if col == 'signal' else 3, bevel=0)
    # Lampen-Fassungen, Taster, Kabelkanal
    lamps = []
    for i, (nm, col) in enumerate((('lamp_green', 'green'), ('lamp_yellow', 'signal'), ('lamp_red', 'red'))):
        lp = Vector((0.5, cy1 + 0.02, 1.45 - i * 0.22))
        W.cylinder(mb, lp - Vector((0, 0.02, 0)), lp + Vector((0, 0.02, 0)), 0.075, 8, 'black')
        lm = K.MB()
        W.lathe(lm, W.axis_M(lp + Vector((0, 0.02, 0)), (0, 1, 0)), [(0.06, 0), (0.06, 0.03), (0, 0.06)], 8,
                C(col, emit=True))
        lamps.append((nm, lm, tuple(lp + Vector((0, 0.02, 0))), None))
    for k in range(3):
        box(mb, (-0.45 + k * 0.15, cy1 + 0.02, 0.7), (0.08, 0.04, 0.08), ('green', 'signal', 'red')[k], 3, bevel=0)
    box(mb, (0.5, cy1 + 0.02, 0.7), (0.2, 0.04, 0.2), 'signal', 4, bevel=0)
    box(mb, (0.5, cy1 + 0.045, 0.7), (0.1, 0.02, 0.1), 'red', bevel=0, emit=True)
    for x in (-0.55, 0.55):
        box(mb, (x, cy1 + 0.01, 0.35), (0.3, 0.02, 0.3), 'blech_light', bevel=0)
        for z in (0.28, 0.35, 0.42):
            box(mb, (x, cy1 + 0.025, z), (0.24, 0.01, 0.025), 'blech_dark', bevel=0)
    P.bolt_sign(mb, 0.0, cy1 + 0.02, 0.4, 0.22)
    box(mb, (0.0, -0.75, 0.15), (1.9, 0.25, 0.1), 'blech_dark', bevel=0)   # Kabelkanal
    # Zeiger (eigenes Objekt), Ursprung auf der Achse, zeigt in Ruhe senkrecht nach oben
    nd = K.MB()
    nc = gc + Vector((0, 0.085, 0))
    Mn = Matrix.Translation(nc)
    KK.box_m(nd, Mn, (0.018, 0.012, 0.27), 'red', bevel=0, offset=(0, 0, 0.11))
    W.cylinder(nd, nc - Vector((0, 0.005, 0)), nc + Vector((0, 0.02, 0)), 0.035, 8, 'black')
    parts = [('grid_panel_body', mb, None, None), ('needle', nd, tuple(nc), None)] + lamps
    return {'name': 'grid_panel', 'dir': 'power', 'budget': (0, 1500), 'parts': parts,
            'empties': [('power_in', (0.0, -0.75, 0.2))], 'footprint': (-1, 1, -1, 1),
            'view': {'human': (1.6, 0.4)}}


# ------------------------------------------------------------------ H4 Tankwagen

TT_WR, TT_WW, TT_X = 0.5, 0.4, 0.98
TT_AX = {'f': 2.6, 'r1': -2.0, 'r2': -3.1}


def tanker_body():
    mb = K.MB()
    # Rahmen
    box(mb, (0, -0.1, 0.8), (0.9, 7.2, 0.26), 'blech_dark', bevel=0)
    for y in TT_AX.values():
        W.cylinder(mb, (-0.8, y, TT_WR), (0.8, y, TT_WR), 0.07, 6, 'blech_dark')
    # Kotfluegel
    for s in (-1, 1):
        box(mb, (s * TT_X, TT_AX['f'], 1.08), (0.5, 1.25, 0.06), 'blech_dark', bevel=0)
        box(mb, (s * TT_X, -2.55, 1.1), (0.5, 2.4, 0.06), 'blech_dark', bevel=0)
    # Fahrerhaus (vorn, Front +Y)
    box(mb, (0, 2.85, 1.95), (2.4, 1.6, 1.9), 'orange', 3, bevel=0.15)
    box(mb, (0, 3.66, 2.35), (2.1, 0.04, 0.75), 'glass_dark', bevel=0)
    for s in (-1, 1):
        box(mb, (s * 1.205, 3.1, 2.35), (0.02, 0.8, 0.65), 'glass_dark', bevel=0)
        box(mb, (s * 1.25, 3.55, 2.3), (0.06, 0.1, 0.4), 'black', bevel=0)
        box(mb, (s * 0.85, 3.67, 1.25), (0.3, 0.05, 0.18), 'light', bevel=0, emit=True)
    box(mb, (0, 3.68, 1.55), (1.3, 0.04, 0.4), 'blech_dark', bevel=0)
    for k in range(4):
        box(mb, (0, 3.7, 1.4 + k * 0.1), (1.2, 0.02, 0.03), 'steel', 4, bevel=0)
    box(mb, (0, 3.68, 0.9), (2.4, 0.16, 0.3), 'steel', 2, bevel=0)                       # Stossfaenger
    box(mb, (0, 2.85, 2.95), (2.0, 1.2, 0.12), 'orange', 4, bevel=0)
    for x in (-0.4, 0.0, 0.4):
        box(mb, (x, 3.3, 3.04), (0.14, 0.08, 0.07), 'glow', bevel=0, emit=True)
    # Warntafel (orange, ohne Zahl) vorn und hinten
    box(mb, (0, 3.69, 1.15), (0.4, 0.02, 0.3), 'orange', 4, bevel=0)
    # Tank (liegender Zylinder) auf Saetteln
    tz = 1.95
    W.lathe(mb, W.axis_M((0, 1.95, tz), (0, -1, 0)),
            [(0, 0), (0.85, 0.08), (1.05, 0.3), (1.08, 0.6), (1.08, 4.9), (1.05, 5.2), (0.85, 5.42), (0, 5.5)], 12,
            [C('steel', 5), C('steel', 4), C('steel', 4), C('stainless'), C('steel', 4), C('steel', 4), C('steel', 5)],
            phase=math.pi / 12)
    for y in (1.2, -0.6, -2.4):
        W.lathe(mb, W.axis_M((0, y + 0.05, tz), (0, -1, 0)), [(1.1, 0), (1.1, 0.1)], 12, C('orange'),
                phase=math.pi / 12)
        box(mb, (0, y, 1.1), (1.4, 0.2, 0.5), 'blech_dark', bevel=0)
    # Laufsteg + Domdeckel oben, Gelaender
    box(mb, (0, -0.8, tz + 1.12), (0.5, 4.4, 0.04), 'steel', 3, bevel=0)
    for y in (0.6, -0.8, -2.2):
        W.cylinder(mb, (0, y, tz + 1.0), (0, y, tz + 1.2), 0.2, 8, 'steel', 4)
    # Heck: Armaturenkasten hinten rechts mit Abgabestutzen, Leiter, Leuchten
    box(mb, (0, -3.62, 0.95), (2.4, 0.1, 0.16), 'steel', 2, bevel=0)
    box(mb, (0.8, -3.45, 1.35), (0.7, 0.35, 0.5), 'blech', bevel=0)
    W.cylinder(mb, (1.0, -3.45, 1.3), (1.0, -3.7, 1.3), 0.08, 6, 'oil')
    W.cylinder(mb, (1.0, -3.7, 1.3), (1.0, -3.76, 1.3), 0.11, 6, 'orange')
    box(mb, (0, -3.58, 2.2), (0.4, 0.02, 0.3), 'orange', 4, bevel=0)
    for s in (-1, 1):
        box(mb, (s * 1.0, -3.68, 0.95), (0.25, 0.02, 0.12), 'red', bevel=0, emit=True)
    for k in range(5):
        box(mb, (-0.6, -3.55, 1.3 + k * 0.3), (0.35, 0.03, 0.03), 'steel', 4, bevel=0)
    for x in (-0.78, -0.42):
        box(mb, (x, -3.55, 2.0), (0.03, 0.03, 1.5), 'steel', 3, bevel=0)
    # Seitliche Kisten / Schlauchrohr
    for s in (-1, 1):
        W.cylinder(mb, (s * 0.95, -1.4, 1.05), (s * 0.95, 0.9, 1.05), 0.1, 6, 'steel', 3)
        box(mb, (s * 0.95, 1.35, 1.0), (0.3, 0.5, 0.4), 'blech_dark', bevel=0)
    return mb


def tanker_truck():
    bones = []
    parts = [('tanker_body', tanker_body(), None, 'root')]
    wheels = []
    for ax, y in TT_AX.items():
        for s, sn in ((-1, 'l'), (1, 'r')):
            nm = 'wheel_%s_%s' % (ax, sn)
            c = (s * TT_X, y, TT_WR)
            wb = K.MB()
            h = Vector((TT_WW / 2, 0, 0))
            cv = Vector(c)
            W.cylinder(wb, cv - h, cv + h, TT_WR, 12, 'tire', cap_name='rubber')
            W.cylinder(wb, cv - h * 1.08, cv + h * 1.08, TT_WR * 0.55, 8, 'steel', 3, cap_name='steel')
            for k in range(4):
                a = TAU * k / 4 + 0.4
                o = Vector((0, math.cos(a), math.sin(a))) * TT_WR * 0.35
                box(wb, tuple(cv + o + h * 1.1 * s), (0.03, 0.06, 0.06), 'blech_dark', bevel=0)
            bones.append((nm, c, (c[0] + 0.3, c[1], c[2]), 'root'))
            parts.append((nm, wb, c, nm))
            wheels.append(nm)

    def drive(t):
        return {w: {'rot': (0, -TAU * t, 0)} for w in wheels}
    spec = {'name': 'tanker_truck', 'dir': 'vehicles', 'budget': (0, 2500), 'bones': bones, 'parts': parts,
            'empties': [('hose', (1.0, -3.76, 1.3))],
            'actions': {'drive': (drive, 24, True), 'idle': (still, 24, True)},
            'footprint': (-1.3, 1.3, -4.0, 4.0), 'view': {'human': (2.0, 0.0), 'markers': True}}
    return [spec, far_spec('tanker_truck_far', tanker_far(), d='vehicles')]


def tanker_far():
    mb = K.MB()
    box(mb, (0, 2.85, 1.75), (2.4, 1.6, 2.3), 'orange', bevel=0)
    box(mb, (0, 3.66, 2.35), (2.0, 0.04, 0.7), 'glass_dark', bevel=0)
    W.cylinder(mb, (0, 1.95, 1.95), (0, -3.55, 1.95), 1.08, 8, 'stainless')
    box(mb, (0, -0.3, 0.8), (1.0, 7.4, 0.3), 'blech_dark', bevel=0)
    for y in TT_AX.values():
        W.cylinder(mb, (-1.18, y, TT_WR), (1.18, y, TT_WR), TT_WR, 6, 'tire')
    return mb


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([coal_mine, oil_pump, node_marker, tanker_truck, grid_panel], 'power', 'supply', cols=4, argv=_args)
    print('DONE')
