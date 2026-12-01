"""Cut All the Trees – Werk F3: fehlende Bauteile und Lieferwagen (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_factory_f3.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/factory/<id>.glb + <id>_far.glb (storage_box, storage_hall, truck_station, foundation,
chipper, board_press) und assets/models/vehicles/delivery_van.glb + _far, ergaenzt die Manifeste.
Vorschauen nach build/model_previews/werk/ (nicht eingecheckt).

Konventionen wie werk_factory.py (2-m-Raster, Ursprung Mitte der Grundflaeche unten, Front +Y, Oeffnungen auf
0,8 m, Empty genau in der Oeffnung auf der Feldgrenze). Ports wie in balance.json factory3.parts
(Meter relativ zur Mitte). KEINE Schrift auf den Modellen: die Werks-Darstellung spiegelt Modelle.

F1 storage_box   2x2  Lagerkiste (Holzverschlag im Stahlrahmen, oben offen mit Brettstapeln): in, out_main
F2 storage_hall  4x4  Lagerhalle (Satteldach, Rolltor): in, in_2 (links), out_main, out_side (rechts)
F3 truck_station 3x2  Verladestation: Rampe, Dock mit Puffern, Vordach, Ampel: in, out_main
F4 foundation    2x2  Fundamentplatte 1,0 m hoch (oben = Ebene 1), keine Ports
F5 chipper       2x2  Hacker: Trichter, Trommelgehaeuse, Schwungrad "rotor", Auswurfrohr: in, out_main
F6 board_press   2x2  Plattenpresse: Portal, Pressplatte "platen": in, in_2 (links), out_main
V1 delivery_van       Kastenwagen 5,4 x 2,1 x 2,6 m, Raeder wheel_* (drive/idle)
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_factory as F  # noqa: E402

importlib.reload(F)
W = F.W
K, KK, C, box = W.K, W.KK, W.C, W.box
Z = W.BELT_Z
DIR = 'factory'
TAU = 2 * math.pi
ROT = {'+Y': 0.0, '-Y': math.pi, '+X': -math.pi / 2, '-X': math.pi / 2}
W.ART = os.path.join(W.ROOT, 'build', 'model_previews', 'werk')


def gate(mb, center, facing, w=0.9, h=0.7, t=0.08):
    """Freistehende Oeffnungsmarkierung (Pfosten bis zum Boden + Warnstreifen-Sturz), Vorderkante auf center."""
    c = Vector(center)
    M = Matrix.Translation((c.x, c.y, 0)) @ Matrix.Rotation(ROT[facing], 4, 'Z')
    top = c.z + h / 2
    for s in (-1, 1):
        KK.box_m(mb, M, (t, 0.1, top + t), 'orange', bevel=0, offset=(s * (w / 2 + t / 2), -0.05, (top + t) / 2))
    n = 4
    for k in range(n):
        KK.box_m(mb, M, ((w + 2 * t) / n, 0.1, t), 'signal' if k % 2 == 0 else 'black', 4 if k % 2 == 0 else 3,
                 bevel=0, offset=(-(w + 2 * t) / 2 + (w + 2 * t) / n * (k + 0.5), -0.05, top + t / 2))


def slats(mb, cx, cy, sx, sy, z0, z1, n, name='wood', base=2):
    """Umlaufende Bretterfugen (duenne Baender knapp ausserhalb der Wand)."""
    for k in range(1, n):
        z = z0 + (z1 - z0) * k / n
        box(mb, (cx, cy, z), (sx + 0.02, sy + 0.02, 0.035), name, base, bevel=0)


def pallet(mb, x, y, z=0.0, rot=False, load=None):
    sx, sy = (1.2, 0.8) if not rot else (0.8, 1.2)
    for k in (-1, 0, 1):
        if rot:
            box(mb, (x + k * 0.33, y, z + 0.05), (0.1, sy, 0.1), 'wood', 2, bevel=0)
        else:
            box(mb, (x, y + k * 0.33, z + 0.05), (sx, 0.1, 0.1), 'wood', 2, bevel=0)
    box(mb, (x, y, z + 0.12), (sx, sy, 0.04), 'wood_light', 3, bevel=0)
    if load == 'boxes':
        for i, (dx, dy, dz) in enumerate(((-0.28, -0.18, 0), (0.28, -0.18, 0), (-0.28, 0.2, 0), (0.28, 0.2, 0),
                                          (0.0, 0.0, 0.42))):
            box(mb, (x + dx, y + dy, z + 0.35 + dz), (0.52, 0.36, 0.4), 'cardboard' if i % 2 else 'cardboard_dark',
                bevel=0)
    elif load == 'planks':
        F.plank_stack(mb, x - 0.22, y, z + 0.14, nx=3, nz=4, L=sy * 0.95, axis='Y' if not rot else 'X')


# ------------------------------------------------------------------ F1 storage_box (2x2)

def storage_box():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False, chute=0.28)
    # Holzverschlag im Stahlrahmen, oben offen
    box(mb, (0, 0, 1.2), (3.6, 3.44, 2.2), 'wood_light', 3, bevel=0)
    slats(mb, 0, 0, 3.6, 3.44, 0.1, 2.3, 6)
    for x in (-1.8, 1.8):
        for y in (-1.72, 1.72):
            box(mb, (x, y, 1.25), (0.14, 0.14, 2.3), 'blech_dark', bevel=0)
    for z in (0.16, 2.32):
        for s in (-1, 1):
            box(mb, (0, s * 1.72, z), (3.74, 0.12, 0.12), 'blech_dark', bevel=0)
            box(mb, (s * 1.8, 0, z), (0.12, 3.56, 0.12), 'blech_dark', bevel=0)
    for s in (-1, 1):  # Diagonalstreben an den Seiten
        W.beam(mb, (s * 1.84, -1.6, 0.3), (s * 1.84, 1.6, 2.2), 0.08, 0.04, 'blech', 3, x_hint=(1, 0, 0))
    # Inhalt: Brettstapel oben sichtbar
    for x, y in ((-0.95, -0.9), (-0.95, 0.85), (0.9, -0.9), (0.9, 0.85)):
        F.plank_stack(mb, x, y, 2.3, nx=3, nz=2, L=1.5)
    # Fuellstandsanzeige (Pegelleiste ohne Schrift) und Gabelstapler-Taschen
    box(mb, (1.82, 1.2, 1.25), (0.05, 0.18, 1.9), 'white', 4, bevel=0)
    box(mb, (1.85, 1.2, 0.85), (0.03, 0.12, 1.1), 'green', bevel=0, emit=True)
    for x in (-0.9, 0.9):
        box(mb, (x, 1.725, 0.32), (0.6, 0.02, 0.16), 'black', bevel=0)
        box(mb, (x, -1.725, 0.32), (0.6, 0.02, 0.16), 'black', bevel=0)
    W.lamp(mb, (1.8, 1.72, 2.38))
    return {'name': 'storage_box', 'dir': DIR, 'budget': (300, 2000),
            'parts': [('storage_box_body', mb, None, None)], 'empties': em,
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ F2 storage_hall (4x4)

def storage_hall():
    mb = K.MB()
    W.plinth(mb, -4, 4, -4, 4)
    hw, wall_h = 3.8, 4.3
    W.panel_box(mb, (0, 0, 0.1 + wall_h / 2), (2 * hw, 2 * hw, wall_h), name='blech')
    box(mb, (0, 0, 0.45), (2 * hw + 0.04, 2 * hw + 0.04, 0.7), 'concrete', 3, bevel=0)  # Sockel
    em = []
    for name, c, facing in (('in', (-1, -4, Z), '-Y'), ('in_2', (-4, -1, Z), '-X'),
                            ('out_main', (-1, 4, Z), '+Y'), ('out_side', (4, -1, Z), '+X')):
        W.port(mb, c, facing, chute=0.2)
        em.append((name, c))
    # Satteldach (First entlang Y), Giebelfelder, Lichtband, Lueftungshauben
    eave, ridge = 0.1 + wall_h, 0.1 + wall_h + 1.35
    run = hw + 0.1
    ang = math.atan2(ridge - eave, run)
    L = math.hypot(run, ridge - eave)
    for s in (-1, 1):
        M = Matrix.Translation((s * run / 2, 0, (eave + ridge) / 2)) @ Matrix.Rotation(s * ang, 4, 'Y')
        KK.box_m(mb, M, (L + 0.05, 2 * hw + 0.3, 0.14), 'roof', 3, bevel=0, offset=(0, 0, 0.07))
        KK.box_m(mb, M, (0.9, 2 * hw - 0.6, 0.03), 'glass', bevel=0, offset=(-s * 0.4, 0, 0.155))
        box(mb, (s * (run - 0.04), 0, eave - 0.05), (0.1, 2 * hw + 0.3, 0.1), 'blech_dark', bevel=0)  # Rinne
        for y in (-hw - 0.06, hw + 0.06):
            W.cylinder(mb, (s * (hw + 0.06), y, 0.15), (s * (hw + 0.06), y, eave - 0.05), 0.06, 6, 'blech_dark')
    for y in (-hw, hw):
        sgn = 1 if y > 0 else -1
        W.quad(mb, [(-hw, y, eave), (hw, y, eave), (0, y, ridge - 0.05)], C('blech', 4), (0, y - sgn * 0.5, eave + 0.4))
    for y in (-2.2, 0.0, 2.2):
        W.cylinder(mb, (0, y, ridge - 0.1), (0, y, ridge + 0.35), 0.28, 8, 'blech_light', cap_name='blech_dark')
    # Rolltor vorn rechts, Personentuer links, Leuchten, Rammschutz
    box(mb, (2.0, hw + 0.04, 1.75), (2.4, 0.06, 3.3), 'blech_dark', bevel=0)
    for k in range(10):
        box(mb, (2.0, hw + 0.08, 0.3 + k * 0.32), (2.36, 0.03, 0.04), 'blech', 2, bevel=0)
    box(mb, (2.0, hw + 0.1, 3.5), (2.6, 0.18, 0.3), 'orange', bevel=0)
    for x in (0.7, 3.3):
        W.hazard_bar(mb, (x, hw + 0.07, 0.7), (0.12, 0.12, 1.2), 'Z')
    box(mb, (-hw - 0.03, 2.3, 1.15), (0.06, 1.0, 2.1), 'container_blue', bevel=0)
    box(mb, (-hw - 0.07, 2.65, 1.1), (0.04, 0.1, 0.04), 'steel', 4, bevel=0)
    for p in ((2.0, hw + 0.1, 3.68), (-hw - 0.1, 2.3, 2.6), (-1.0, -hw - 0.1, 2.2), (hw + 0.1, -1.0, 2.2)):
        W.lamp(mb, p)
    return {'name': 'storage_hall', 'dir': DIR, 'budget': (800, 3000),
            'parts': [('storage_hall_body', mb, None, None)], 'empties': em,
            'footprint': (-4, 4, -4, 4), 'view': {'human': (4.8, 0)}}


# ------------------------------------------------------------------ F3 truck_station (3x2)

def truck_station():
    mb = K.MB()
    dock_z, dock_y = 0.6, 0.55
    # Dock (Beton) mit Stahlkante und Puffern, Rampe links
    box(mb, (0, (-1.98 + dock_y) / 2, dock_z / 2), (5.96, dock_y + 1.98, dock_z), 'concrete', 3, bevel=0)
    box(mb, (0, dock_y - 0.03, dock_z - 0.03), (5.96, 0.06, 0.06), 'steel', 2, bevel=0)
    W.hazard_bar(mb, (1.0, dock_y + 0.01, dock_z - 0.12), (3.8, 0.02, 0.1), 'X')
    for x in (0.9, 2.3):
        box(mb, (x, dock_y + 0.08, 0.35), (0.28, 0.16, 0.3), 'rubber', bevel=0)
    W.prism(mb, [(-2.9, dock_y, 0), (-2.9, dock_y, dock_z), (-2.9, 1.97, 0.04), (-2.9, 1.97, 0)], (1.5, 0, 0),
            'concrete', 4)
    ra, rb = Vector((-2.15, dock_y, dock_z)), Vector((-2.15, 1.97, 0.04))
    Mr = K.frame_matrix((ra + rb) / 2, rb - ra, (1, 0, 0))
    for s in (-1, 1):
        KK.box_m(mb, Mr, (0.06, (rb - ra).length, 0.05), 'signal', 4, bevel=0, offset=(s * 0.72, 0, 0.02))
    # Rueckwand mit Eingang, Band vom Eingang ueber das Dock bis vorn
    W.panel_box(mb, (0, -1.9, 1.35), (5.96, 0.12, 2.5), axis_faces=('+Y', '-Y'))
    W.port(mb, (0, -2, Z), '-Y')
    F.static_belt(mb, (0, -1.8), (0, dock_y), legs=False)
    F.static_belt(mb, (0, dock_y), (0, 1.95))
    gate(mb, (0, 2, Z), '+Y')
    # Vordach auf vier Stuetzen, Ampel, Torabdichtung
    F.posts_roof(mb, -2.95, 2.95, -1.95, 1.95, 3.7, 3.4, roof='blech')
    W.cylinder(mb, (2.7, 1.7, 0.1), (2.7, 1.7, 2.6), 0.05, 6, 'blech_dark')
    box(mb, (2.7, 1.76, 2.5), (0.2, 0.1, 0.5), 'black', bevel=0)
    box(mb, (2.7, 1.82, 2.62), (0.12, 0.02, 0.12), 'red', bevel=0, emit=True)
    box(mb, (2.7, 1.82, 2.38), (0.12, 0.02, 0.12), 'green', bevel=0, emit=True)
    for s in (-1, 1):
        box(mb, (1.6 + s * 1.0, dock_y + 0.12, 2.0), (0.2, 0.25, 2.6), 'rubber', bevel=0)
    box(mb, (1.6, dock_y + 0.12, 3.15), (2.2, 0.25, 0.3), 'rubber', bevel=0)
    # Ware auf dem Dock: Paletten, Hubwagen
    pallet(mb, 1.6, -1.05, dock_z, load='boxes')
    pallet(mb, 1.6, 0.0, dock_z, load='planks')
    pallet(mb, -1.7, -1.1, dock_z, rot=True, load='boxes')
    box(mb, (-1.6, 0.1, dock_z + 0.06), (0.55, 1.0, 0.06), 'orange', bevel=0)
    W.beam(mb, (-1.6, 0.6, dock_z + 0.1), (-1.6, 0.9, dock_z + 1.1), 0.05, 0.05, 'blech_dark', 2)
    box(mb, (-1.6, 0.92, dock_z + 1.12), (0.3, 0.05, 0.05), 'black', bevel=0)
    W.lamp(mb, (-2.85, 1.85, 3.45))
    return {'name': 'truck_station', 'dir': DIR, 'budget': (600, 3000),
            'parts': [('truck_station_body', mb, None, None)],
            'empties': [('in', (0, -2, Z)), ('out_main', (0, 2, Z)), ('van_park', (0, 7.0, 0))],
            'footprint': (-3, 3, -2, 2), 'view': {'human': (3.6, 0)}}


# ------------------------------------------------------------------ F4 foundation (2x2)

def foundation():
    mb = K.MB()
    top = 1.0
    box(mb, (0, 0, top / 2), (4.0, 4.0, top), 'concrete', 3, bevel=0)
    box(mb, (0, 0, top - 0.02), (3.7, 3.7, 0.045), 'concrete', 4, bevel=0)
    for s in (-1, 1):  # Stahl-Kantenwinkel oben
        box(mb, (0, s * 1.985, top - 0.04), (4.0, 0.03, 0.08), 'steel', 2, bevel=0)
        box(mb, (s * 1.985, 0, top - 0.04), (0.03, 3.94, 0.08), 'steel', 2, bevel=0)
    for x in (-1.0, 1.0):  # Schalungsfugen
        for s in (-1, 1):
            box(mb, (x, s * 1.996, 0.45), (0.03, 0.01, 0.8), 'concrete', 2, bevel=0)
            box(mb, (s * 1.996, x, 0.45), (0.01, 0.03, 0.8), 'concrete', 2, bevel=0)
    for x in (-1.5, 1.5):  # Ankerbolzen und Eck-Warnwinkel
        for y in (-1.5, 1.5):
            W.cylinder(mb, (x, y, top), (x, y, top + 0.05), 0.04, 6, 'steel', 4)
    for sx in (-1, 1):
        for sy in (-1, 1):
            W.hazard_bar(mb, (sx * 1.75, sy * 1.94, top + 0.005), (0.4, 0.06, 0.01), 'X', n=4)
            W.hazard_bar(mb, (sx * 1.94, sy * 1.75, top + 0.005), (0.06, 0.4, 0.01), 'Y', n=4)
    return {'name': 'foundation', 'dir': DIR, 'budget': (60, 800),
            'parts': [('foundation_body', mb, None, None)], 'empties': [('top', (0, 0, top))],
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ F5 chipper (2x2)

def chipper():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False)
    F.static_belt(mb, (-1, -1.95), (-1, -1.15))
    # Einzugstrichter
    W.cylinder(mb, (-1, -0.95, 1.0), (-1, -0.95, 1.75), 0.42, 4, 'orange', r2=0.85, cap=False, phase=math.pi / 4)
    box(mb, (-1, -0.95, 0.95), (0.62, 0.62, 0.12), 'blech_dark', bevel=0)
    # Trommelgehaeuse (Achse X) auf Sockel, Schutzgitter
    box(mb, (-0.9, 0.05, 0.4), (1.5, 1.4, 0.6), 'blech_dark', bevel=0)
    W.cylinder(mb, (-1.6, 0.05, 1.15), (-0.25, 0.05, 1.15), 0.72, 12, 'orange', cap_name='blech_dark')
    for k in (-1.3, -0.95, -0.6):
        W.cylinder(mb, (k - 0.03, 0.05, 1.15), (k + 0.03, 0.05, 1.15), 0.75, 12, 'blech', cap=False)
    # Motor + Riemenschutz rechts, Schwungrad "rotor" aussen am Gehaeuse
    F.motor(mb, (1.6, 0.4, 0.55), (0.55, 0.4, 0.55), 0.24)
    box(mb, (0.15, 0.25, 0.85), (0.14, 0.7, 1.0), 'signal', 4, bevel=0)
    # Auswurfrohr ueber den Ausgang
    W.pipe(mb, [(-1, 0.25, 1.8), (-1, 0.35, 2.45), (-1, 1.05, 2.75), (-1, 1.45, 2.5), (-1, 1.5, 2.15)], 0.2,
           'orange', sides=8)
    W.cylinder(mb, (-1, 1.5, 2.15), (-1, 1.52, 1.95), 0.26, 8, 'blech_dark', r2=0.3, cap=False)
    F.static_belt(mb, (-1, 1.0), (-1, 1.95))
    for i, (x, y) in enumerate(((-1.15, 1.35), (-0.85, 1.6), (-1.05, 1.75), (-0.95, 1.2))):
        K.add_shape(mb, K.OCTA, (x, y, Z + 0.05), (0.2, 0.17, 0.08), None, lambda n: C('chips'), smooth=False, rot=i)
    F.control_panel(mb, 1.3, -1.4, '+Y')
    F.floor_hazard(mb, -1.75, -0.25, -1.75, -0.15)
    W.lamp(mb, (0.15, 0.25, 1.37))
    ro = K.MB()
    rc = Vector((-0.1, 0.05, 1.15))
    W.cylinder(ro, rc - Vector((0.06, 0, 0)), rc + Vector((0.06, 0, 0)), 0.55, 12, 'steel', 3, cap_name='steel')
    W.cylinder(ro, rc - Vector((0.08, 0, 0)), rc + Vector((0.08, 0, 0)), 0.14, 8, 'blech_dark')
    for k in range(3):
        a = TAU * k / 3
        W.beam(ro, rc + Vector((0.07, math.cos(a) * 0.15, math.sin(a) * 0.15)),
               rc + Vector((0.07, math.cos(a) * 0.5, math.sin(a) * 0.5)), 0.03, 0.08, 'orange', 3, x_hint=(1, 0, 0))
    return {'name': 'chipper', 'dir': DIR, 'budget': (800, 3000),
            'bones': [('rotor', tuple(rc), tuple(rc + Vector((0.4, 0, 0))), 'root')],
            'parts': [('chipper_body', mb, None, 'root'), ('rotor', ro, tuple(rc), 'rotor')],
            'empties': em + [('chips', (-1, 1.5, 1.95))],
            'actions': {'work': (F.spin('rotor', 6), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ F6 board_press (2x2)

PRESS_UP = 1.75
PRESS_STROKE = 0.72


def board_press():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2)
    em = F.ports(mb, 2, 2, side=False)
    W.port(mb, (-2, -1, Z), '-X')
    em.append(('in_2', (-2, -1, Z)))
    F.static_belt(mb, (-1, -1.95), (-1, -0.95))
    F.static_belt(mb, (-1.95, -1), (-1.55, -1), width=0.8)
    F.static_belt(mb, (-1, 0.95), (-1, 1.95))
    # Portal: Bett, vier Saeulen, Querhaupt mit Hydraulikzylindern
    box(mb, (-1, 0, 0.4), (1.9, 1.9, 0.6), 'blech_dark', bevel=0)
    box(mb, (-1, 0, 0.75), (1.8, 1.8, 0.1), 'steel', 3, bevel=0)
    box(mb, (-1, 0, 0.83), (1.5, 1.5, 0.06), 'chips', bevel=0)  # Spanmatte
    for x in (-1.82, -0.18):
        for y in (-0.82, 0.82):
            W.cylinder(mb, (x, y, 0.7), (x, y, 2.9), 0.09, 8, 'steel', 4)
    box(mb, (-1, 0, 3.05), (2.0, 2.0, 0.45), 'orange', bevel=0)
    for y in (-0.45, 0.45):
        W.cylinder(mb, (-1, y, 3.27), (-1, y, 3.75), 0.2, 8, 'blech_dark', cap_name='steel')
    W.hazard_bar(mb, (-1, 1.005, 3.05), (2.0, 0.02, 0.12), 'X')
    # Hydraulikaggregat rechts mit Leitungen, Bedienpult, Plattenstapel auf Palette
    W.panel_box(mb, (1.15, -1.05, 0.75), (1.2, 1.3, 1.3), name='blech')
    W.cylinder(mb, (1.15, -1.05, 1.4), (1.15, -1.05, 1.65), 0.3, 8, 'container_blue')
    W.pipe(mb, [(0.9, -0.6, 1.3), (0.4, -0.45, 2.2), (-0.1, -0.45, 3.0)], 0.05, 'black', sides=4)
    W.pipe(mb, [(1.3, -0.6, 1.3), (0.6, -0.2, 2.4), (-0.1, 0.0, 3.05)], 0.05, 'black', sides=4)
    F.control_panel(mb, 1.3, 0.4, '+Y')
    pallet(mb, 1.05, 1.4, 0.1)
    for k in range(6):
        box(mb, (1.05, 1.4, 0.3 + k * 0.05), (1.1, 0.75, 0.045), 'chips' if k % 2 == 0 else 'pellet', bevel=0)
    for k in range(3):  # fertige Platten auf dem Auslaufband
        box(mb, (-1, 1.45, Z + 0.05 + k * 0.04), (0.85, 0.85, 0.035), 'chips' if k % 2 == 0 else 'pellet', bevel=0)
    W.lamp(mb, (-0.15, 0.85, 3.28))
    pl = K.MB()
    pc = Vector((-1, 0, PRESS_UP))
    box(pl, pc, (1.65, 1.65, 0.22), 'steel', 4, bevel=0)
    box(pl, pc + Vector((0, 0, 0.16)), (1.3, 1.3, 0.1), 'blech_dark', bevel=0)
    for y in (-0.45, 0.45):
        W.cylinder(pl, pc + Vector((0, y, 0.2)), pc + Vector((0, y, 1.55)), 0.09, 8, 'chrome')
    for s in (-1, 1):
        W.hazard_bar(pl, pc + Vector((0, s * 0.83, 0)), (1.65, 0.02, 0.12), 'X')

    def work(t):
        if t < 0.35:
            z = -PRESS_STROKE * W.smooth(t / 0.35)
        elif t < 0.6:
            z = -PRESS_STROKE
        else:
            z = -PRESS_STROKE * (1 - W.smooth((t - 0.6) / 0.4))
        return {'platen': {'loc': (0, z, 0)}}
    return {'name': 'board_press', 'dir': DIR, 'budget': (800, 3000),
            'bones': [('platen', tuple(pc), tuple(pc + Vector((0, 0, 0.5))), 'root')],
            'parts': [('board_press_body', mb, None, 'root'), ('platen', pl, tuple(pc), 'platen')],
            'empties': em,
            'actions': {'work': (work, W.LOOP, False), 'idle': F.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0), 'frame': 20}}


# ------------------------------------------------------------------ V1 delivery_van

VW_R, VW_W, VW_X = 0.36, 0.24, 0.88
VW_AX = {'f': 1.75, 'r': -1.55}


def van_body():
    mb = K.MB()
    # Fahrgestell, Kastenaufbau, Fahrerhaus, Motorhaube
    box(mb, (0, -0.1, 0.5), (1.8, 5.1, 0.2), 'blech_dark', bevel=0)
    box(mb, (0, -1.0, 1.6), (2.08, 3.4, 2.0), 'white', 4, bevel=0)
    box(mb, (0, 1.35, 1.35), (1.98, 1.3, 1.5), 'white', 4, bevel=0)
    box(mb, (0, 2.3, 0.92), (1.9, 0.75, 0.66), 'white', 4, bevel=0)
    ws_a, ws_b = Vector((0, 2.02, 1.25)), Vector((0, 1.6, 2.1))
    Mw = K.frame_matrix((ws_a + ws_b) / 2, ws_b - ws_a, (1, 0, 0))
    KK.box_m(mb, Mw, (1.9, (ws_b - ws_a).length, 0.1), 'white', 4, bevel=0)
    KK.box_m(mb, Mw, (1.7, (ws_b - ws_a).length * 0.85, 0.02), 'glass_dark', bevel=0, offset=(0, 0, 0.05))
    for s in (-1, 1):
        box(mb, (s * 0.995, 1.25, 1.75), (0.02, 0.8, 0.55), 'glass_dark', bevel=0)
        box(mb, (s * 1.045, -1.0, 1.15), (0.02, 3.4, 0.22), 'orange', bevel=0)     # Zierstreifen
        box(mb, (s * 1.045, -1.0, 1.35), (0.02, 3.4, 0.06), 'signal', 4, bevel=0)
        box(mb, (s * 1.1, 1.85, 1.75), (0.12, 0.05, 0.2), 'blech_dark', bevel=0)   # Spiegel
        box(mb, (s * 0.7, 2.68, 1.0), (0.3, 0.03, 0.14), 'light', bevel=0, emit=True)
        box(mb, (s * 0.88, -2.715, 1.0), (0.18, 0.03, 0.3), 'red', bevel=0, emit=True)
        for y in VW_AX.values():  # Radlaeufe
            box(mb, (s * 0.97, y, 0.78), (0.18, 0.95, 0.08), 'blech_dark', bevel=0)
    box(mb, (0, 2.7, 0.62), (2.0, 0.14, 0.2), 'blech_dark', bevel=0)     # Stossstange vorn
    box(mb, (0, 2.69, 0.95), (1.0, 0.03, 0.25), 'black', bevel=0)         # Kuehlergrill
    box(mb, (0, -2.73, 0.62), (2.0, 0.1, 0.2), 'blech_dark', bevel=0)
    box(mb, (0, -2.71, 1.6), (0.02, 0.02, 1.9), 'blech_dark', bevel=0)    # Hecktuerfuge
    for x in (-0.5, 0.5):
        box(mb, (x, -2.72, 1.5), (0.06, 0.03, 0.12), 'steel', 4, bevel=0)
    box(mb, (0, 0.85, 2.12), (1.9, 0.5, 0.08), 'orange', bevel=0)         # Dachspoiler
    box(mb, (0, 1.3, 2.13), (0.5, 0.15, 0.07), 'orange', bevel=0, emit=True)  # Rundumleuchte
    return mb


def delivery_van():
    bones, parts, wheels = [], [('delivery_van_body', van_body(), None, 'root')], []
    for ax, y in VW_AX.items():
        for s, sn in ((-1, 'l'), (1, 'r')):
            nm = 'wheel_%s_%s' % (ax, sn)
            c = Vector((s * VW_X, y, VW_R))
            h = Vector((VW_W / 2, 0, 0))
            wb = K.MB()
            W.cylinder(wb, c - h, c + h, VW_R, 12, 'tire', cap_name='rubber')
            W.cylinder(wb, c - h * 1.06, c + h * 1.06, VW_R * 0.55, 8, 'steel', 3, cap_name='steel')
            bones.append((nm, tuple(c), (c.x + 0.3, c.y, c.z), 'root'))
            parts.append((nm, wb, tuple(c), nm))
            wheels.append(nm)

    def drive(t):
        return {w: {'rot': (0, -TAU * t, 0)} for w in wheels}
    return {'name': 'delivery_van', 'dir': 'vehicles', 'budget': (300, 2000), 'bones': bones, 'parts': parts,
            'empties': [('cargo_door', (0, -2.8, 1.0)), ('driver_seat', (-0.45, 1.2, 1.05))],
            'actions': {'drive': (drive, 24, True), 'idle': (F.still, 24, True)},
            'footprint': (-1.2, 1.2, -2.8, 2.8), 'view': {'human': (1.8, 0.0)}}


def delivery_van_far():
    mb = K.MB()
    box(mb, (0, -1.0, 1.6), (2.08, 3.4, 2.0), 'white', 4, bevel=0)
    box(mb, (0, 1.35, 1.35), (1.98, 1.3, 1.5), 'white', 4, bevel=0)
    box(mb, (0, 2.3, 0.92), (1.9, 0.75, 0.66), 'white', 4, bevel=0)
    box(mb, (0, 1.85, 1.75), (1.7, 0.05, 0.55), 'glass_dark', bevel=0)
    for s in (-1, 1):
        box(mb, (s * 1.045, -1.0, 1.2), (0.02, 3.4, 0.3), 'orange', bevel=0)
    for y in VW_AX.values():
        W.cylinder(mb, (-VW_X - VW_W / 2, y, VW_R), (VW_X + VW_W / 2, y, VW_R), VW_R, 6, 'tire')
    return {'name': 'delivery_van_far', 'dir': 'vehicles', 'budget': (0, 200),
            'parts': [('delivery_van_far', mb, None, None)], 'footprint': (-1.2, 1.2, -2.8, 2.8),
            'view': {'markers': False}}


# ------------------------------------------------------------------ Fern-Varianten

F2 = (-2, 2, -2, 2)
P2 = ('box', (0, 0, 0.05), (3.9, 3.9, 0.1), 'concrete')
FAR = [
    F._far('storage_box', F2, [P2, ('box', (0, 0, 1.2), (3.6, 3.44, 2.2), 'wood_light'),
                               ('box', (0, 0, 2.32), (3.74, 3.56, 0.12), 'blech_dark'),
                               ('box', (-0.9, -1.85, 0.8), (1.0, 0.3, 0.8), 'orange'),
                               ('box', (-0.9, 1.85, 0.8), (1.0, 0.3, 0.8), 'orange')]),
    F._far('storage_hall', (-4, 4, -4, 4), [('box', (0, 0, 0.05), (7.9, 7.9, 0.1), 'concrete'),
                                            ('box', (0, 0, 2.25), (7.6, 7.6, 4.3), 'blech'),
                                            ('cone', (0, 0, 4.4), (0, 0, 5.75), 5.6, 0.3, 4, 'roof'),
                                            ('box', (2.0, 3.83, 1.75), (2.4, 0.06, 3.3), 'blech_dark')]),
    F._far('truck_station', (-3, 3, -2, 2), [('box', (0, -0.72, 0.3), (5.96, 2.53, 0.6), 'concrete'),
                                             ('box', (0, -1.9, 1.35), (5.96, 0.12, 2.5), 'blech'),
                                             ('box', (0, 0, 3.55), (5.9, 3.9, 0.15), 'blech'),
                                             ('box', (0, 1.25, 0.75), (1.1, 1.4, 0.1), 'belt_rubber'),
                                             ('box', (-2.15, 1.25, 0.3), (1.5, 1.4, 0.15), 'concrete', 4),
                                             ('box', (2.85, 1.85, 1.7), (0.12, 0.12, 3.4), 'blech_dark'),
                                             ('box', (-2.85, 1.85, 1.7), (0.12, 0.12, 3.4), 'blech_dark')]),
    F._far('foundation', F2, [('box', (0, 0, 0.5), (4.0, 4.0, 1.0), 'concrete')]),
    F._far('chipper', F2, [P2, ('cone', (-1, -0.95, 1.0), (-1, -0.95, 1.75), 0.42, 0.85, 4, 'orange'),
                           ('cyl', (-1.6, 0.05, 1.15), (-0.25, 0.05, 1.15), 0.72, 6, 'orange'),
                           ('box', (-0.9, 0.05, 0.4), (1.5, 1.4, 0.6), 'blech_dark'),
                           ('box', (-1, 0.9, 2.5), (0.4, 1.4, 0.4), 'orange'),
                           ('box', (1.1, 0.4, 0.55), (1.1, 0.5, 0.5), 'blech_dark'),
                           ('box', (-1, 1.45, 0.75), (1.0, 1.0, 0.1), 'belt_rubber')]),
    F._far('board_press', F2, [P2, ('box', (-1, 0, 0.4), (1.9, 1.9, 0.6), 'blech_dark'),
                               ('box', (-1, 0, 1.8), (1.7, 1.7, 2.2), 'steel'),
                               ('box', (-1, 0, 3.05), (2.0, 2.0, 0.45), 'orange'),
                               ('box', (1.15, -1.05, 0.75), (1.2, 1.3, 1.3), 'blech'),
                               ('box', (1.05, 1.4, 0.3), (1.2, 0.8, 0.4), 'chips'),
                               ('box', (-1, 1.45, 0.75), (1.0, 1.0, 0.1), 'belt_rubber')]),
    delivery_van_far,
]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([storage_box, storage_hall, truck_station, foundation, chipper, board_press, delivery_van] + FAR,
              DIR, 'factory_f3', cols=4, argv=_args)
    print('DONE')
