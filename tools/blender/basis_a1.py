"""Cut All the Trees - Basis-Assets A1 (Stufe 1 "Bruchbude") nach den Referenzbloegen des Users (2026-12-05).
Eigene Arbeit, CC0, prozedural.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_a1.py -- [noexport] [only=name,name,...]
Ohne `only` werden alle Modelle gebaut und nach assets/models/base/<name>.glb exportiert
(plus assets/models/base/manifest.json). Noch nicht im Spiel verdrahtet.

Einzelmodelle (Referenz docs/art/ref/<name>/sheet.png):
  wood_chute_s1   Holz-Roehre/Schacht an der Wand. Knoten: chute (Rahmen, Rohr, Rutsche), lamp_glow (emissiv).
                  Empties: drop_point (Roehrenmund, Mitte), drop_end (Ende der Rutsche am Boden).
                  Wandseite = Blender y = 0, Front/Austritt +Y (Godot -Z).
  teleporter_s1   Plattform + Ring + Akku/Generator. Knoten: base (Plattform, Akku, Generator), ring (Metallring mit
                  Kabeln, Ursprung im Ringmittelpunkt), ring_glow (emissiver Innenring, gleicher Ursprung),
                  pad_glow (emissiver Kreis auf der Platte). Empties: stand (Standpunkt Plattform), portal (Ringmitte).
  map_table_s1    Boecke + Platte. Knoten: table (Gestell, Lampe, Becher, Steine, Pins, Rolle), map_surface (Karten-
                  blatt, eigene Material "map_paper" mit kleiner Karten-Textur, UV 0..1 -> Code kann die Textur tauschen).

Basis-Modul-Kit Stufe 1, Raster 4 m (alle Module im Meterraster, Y oben in Godot, Z oben in Blender):
  base_s1_floor      Boden 4x4, Mitte = Zellmitte, Oberkante z=0, Unterkante z=-0.2, gelbe 2-m-Rasterlinien.
  base_s1_wall       Wand 4 m breit, 3 m hoch, 0,2 m dick. Ursprung = Mitte der unteren Kante (Zellrand). Raumseite = +Y.
  base_s1_wall_gate  wie Wand, aber mit Tor-Oeffnung 2,4 x 2,4 m (Rahmen, Warnlampe); Flaeche der Tuer: room_door_s1.
  base_s1_corner     Eckpfosten 0,5 x 0,5 x 3 m, Ursprung am Boden mittig, sitzt auf dem Zellrasterpunkt (deckt die Fuge
                     zweier rechtwinklig stossender Waende).
  base_s1_pillar     Saeule 0,4 x 0,4 x 3 m (frei stehend oder auf Wand-Fugen), Ursprung am Boden mittig.
  base_s1_roof       Decken-/Dachsegment 4x4, Ursprung = Zellmitte auf Bodenhoehe, Wellblech von z=3,0 bis 3,3.
  room_door_s1       zwei Torfluegel (door_l/door_r, Drehpunkt am aeusseren Rand x=-1,2/+1,2, gleitend oder schwingend)
                     und chain_lock (Kette + Vorhaengeschloss, Code blendet es beim Freischalten aus). Passt in die
                     Oeffnung von base_s1_wall_gate (Wandursprung = Tuerursprung).
  Deko: base_s1_tarp (Plane an der Wand, Ursprung unten mittig, Wandebene y=0), base_s1_bucket (Eimer),
        base_s1_tube_light (Neonroehre an Ketten: Knoten housing + light_tube emissiv; Ursprung Mitte Roehre),
        base_s1_barrel (Fass), base_s1_crate (Kiste), base_s1_pallet (Palette).
Konventionen wie tools/blender/werk_common.py: Meter, Z oben (glTF Y oben), Front/Raumseite +Y (Godot -Z), Bau-Palette
(256er) plus Emissionsmaterial fuer leuchtende Flaechen. Budget: Kit-Modul <= 300 Dreiecke, Deko <= 400,
Roehre/Teleporter/Tisch je <= 2500.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
sys.path.insert(0, HERE)
import werk_common as WC  # noqa: E402

KK, K, C = WC.KK, WC.K, WC.KK.C
for _n, _h in (('cyan_glow', '4fe3e8'), ('cyan_dim', '1e8a96')):
    if _n not in [n for n, _ in KK.BIG_SINGLES]:
        KK.BIG_SINGLES.append((_n, _h))
KK.use_big_palette()
C = KK.C
TAU = 2 * math.pi
DIR = 'base'
CELL = 4.0
H = 3.0           # Wandhoehe
X = Vector((1, 0, 0))


# ------------------------------------------------------------------ Helfer

def bx(mb, c, s, name, base=3, emit=False):
    KK.box(mb, c, s, name, base, bevel=0, emit=emit)


def bxm(mb, M, s, name, base=3, offset=(0, 0, 0), emit=False):
    KK.box_m(mb, M, s, name, base, bevel=0, offset=offset, emit=emit)


def cyl(mb, a, b, r, sides, name, base=3, cap=True, r2=None, emit=False):
    """Zylinder/Kegelstumpf mit flachen Deckeln (WC.cylinder); emit nur ueber Einzelfarben."""
    if emit:
        a, b = Vector(a), Vector(b)
        Mx = WC.axis_M(a, b - a)
        cell = C(name, emit=True)
        n = (b - a).length
        WC.lathe(mb, Mx, [(0, 0), (r, 0), (r if r2 is None else r2, n), (0, n)], sides, [cell, cell, cell],
                 phase=math.pi / sides)
    else:
        WC.cylinder(mb, a, b, r, sides, name, base, cap=cap, r2=r2)


def fquad(mb, pts, cell, inside):
    WC.quad(mb, pts, cell, inside)


def rusty(rng, splits, p_rust=0.5, metal=('concrete', 5, 2), ribs='V'):
    """Zellenwahl fuer Wellblech. 'V' (Wand): Rost kriecht von unten als unregelmaessige Streifen je Rippenpaar
    (Hoehe zufaellig, Randrippen staerker), dazu einzelne Tropf-Streifen von oben; 'H' (Tuer): nur kleine verstreute
    Rostflecken, unten haeufiger. Rippen abwechselnd hell/dunkel, damit die Wellung lesbar bleibt."""
    st = {}
    mids = [(splits[j] + splits[j + 1]) / 2 for j in range(len(splits) - 1)]

    def col(k):
        if k not in st:
            st[k] = (rng.uniform(0.0, 0.42) * p_rust * 2 * (1.0 if rng.random() < 0.8 else 0.3),
                     rng.uniform(0.25, 0.7) if rng.random() < 0.2 * p_rust * 2 else 0.0)
        return st[k]

    def fn(i, j, slope):
        if ribs == 'V':
            low, top = col(i // 2)
            low *= 0.55 + 0.9 * ((i * 7919) % 13) / 12.0      # Rippenflanken unterschiedlich hoch
            t = mids[j]
            rust = t < low or t > 1.0 - top
            if i < 2 or i > 8:
                rust = rust or t < 0.1 + rng.uniform(0.0, 0.2)
        else:
            edge = j == 0 or j == len(mids) - 1       # Rost sammelt sich an den Raendern und unten, Mitte bleibt blank
            rust = rng.random() < (0.015 + 0.3 * (1.0 - i / 12.0) ** 3 + (0.18 if edge else 0.0))
        if rng.random() < 0.06:
            rust = not rust
        if rust:
            return C('rust', max(1, min(6, 3 + (1 if slope > 0 else -1) + rng.choice((-1, 0, 0, 1)))))
        return C(metal[0], metal[1] if slope > 0 else metal[2])
    return fn


def corr(mb, M, w, h, depth, period, cell_fn, ribs='V', splits=(0.0, 1.0), n0=0.0):
    """Wellblech-Flaeche als Dreieckswelle. Lokal: x = Breite (-w/2..w/2), z = Hoehe (0..h), y = Normale
    (Wellen von n0 bis n0+depth). ribs 'V': Rippen senkrecht (entlang z), 'H': waagerecht (entlang x).
    splits: Teilung der Flaechen entlang der Rippe (Anteile 0..1) fuer Rost-Streifen."""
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
            idx = [mb.vert(P(a0, n_0, b0)), mb.vert(P(a1, n_1, b0)), mb.vert(P(a1, n_1, b1)),
                   mb.vert(P(a0, n_0, b1))]
            c = sum((mb.v[k] for k in idx), Vector()) / 4
            ins = c - (M.to_3x3() @ Vector((0, 1, 0))) * 1.0
            mb.face(idx, cell_fn(i, j, slope), False, inside=ins)


def up_quad(mb, x0, x1, y0, y1, z, cell):
    fquad(mb, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], cell, ((x0 + x1) / 2, (y0 + y1) / 2, z - 1))


def up_poly(mb, pts2, z, cell):
    pts = [(x, y, z) for x, y in pts2]
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    fquad(mb, pts, cell, (cx, cy, z - 1))


def seg_quad(mb, p, q, w, z, cell):
    """Duenne Linie (Riss, Strich) als Flaeche nach oben von p nach q (xy)."""
    p, q = Vector((p[0], p[1])), Vector((q[0], q[1]))
    d = (q - p).normalized()
    nrm = Vector((-d.y, d.x)) * (w / 2)
    pts = [(p + nrm).to_tuple() + (z,), (q + nrm).to_tuple() + (z,), (q - nrm).to_tuple() + (z,),
           (p - nrm).to_tuple() + (z,)]
    c = (p + q) / 2
    fquad(mb, pts, cell, (c.x, c.y, z - 1))


def dashed(mb, p0, p1, w, z, rng, cell, keep=0.8):
    """Verblasste Strich-Linie entlang einer Achse (p0 -> p1)."""
    p0, p1 = Vector(p0), Vector(p1)
    L = (p1 - p0).length
    d = (p1 - p0) / L
    t = 0.0
    while t < L - 0.05:
        ln = min(rng.uniform(0.35, 1.0), L - t)
        if rng.random() < keep:
            seg_quad(mb, p0 + d * t, p0 + d * (t + ln), w, z, cell)
        t += ln + rng.uniform(0.08, 0.3)


def tube(mb, pts, r, sides, name, base=3, caps=False, emit=False):
    cell = C(name, base, emit)
    K.add_tube(mb, pts, [r] * len(pts), sides, lambda k, i: cell, cap_cell=cell if caps else None,
               cap_start_cell=cell if caps else None)


def spec(name, parts, budget, empties=(), extra=None):
    d = {'name': name, 'dir': DIR, 'budget': (0, budget), 'parts': parts, 'empties': list(empties)}
    if extra:
        d.update(extra)
    return d


# ------------------------------------------------------------------ 1. Holz-Roehre / Schacht

def build_chute():
    mb = K.MB()
    rng = random.Random(3)
    cx, cz = 0.0, 2.0          # Roehrenachse (x, z), Achse entlang +Y
    # Holzrahmen an der Wand (y 0..0.14)
    for s in (-1, 1):
        bx(mb, (s * 1.08, 0.07, 1.55), (0.22, 0.14, 3.1), 'wood', 3)
    bx(mb, (0, 0.07, 3.0), (2.38, 0.14, 0.22), 'wood_dark', 3)
    bx(mb, (0, 0.07, 1.0), (2.38, 0.14, 0.22), 'wood_dark', 3)
    bx(mb, (0, 0.05, 3.2), (1.5, 0.1, 0.18), 'wood', 4)
    for sx in (-1, 1):
        for z in (1.0, 3.0):
            bx(mb, (sx * 1.08, 0.16, z), (0.1, 0.06, 0.1), 'black')
    # Roehre: Zylinder entlang +Y, daran Flansch-Kegel (Trichter) und innen schwarz
    M = WC.axis_M((cx, 0.14, cz), (0, 1, 0))
    prof = [(0.70, 0.0), (0.70, 1.15), (0.86, 1.55), (0.86, 1.65), (0.72, 1.65), (0.60, 1.55), (0.60, 0.2),
            (0.0, 0.2)]
    cells = [C('werk_navy', 2), C('werk_navy_light'), C('rust', 3), C('rust', 4), C('coal'), C('coal'), C('black')]
    WC.lathe(mb, M, prof, 10, cells, phase=math.pi / 10)
    # Eisenbaender und Schrauben
    for y in (0.42, 1.0):
        cyl(mb, (cx, y, cz), (cx, y + 0.09, cz), 0.74, 10, 'steel', 2)
        for k in range(5):
            a = TAU * k / 5 + 0.3
            bx(mb, (cx + math.cos(a) * 0.745, y + 0.045, cz + math.sin(a) * 0.745), (0.09, 0.08, 0.09), 'black')
    # Rostflecken auf den Flaechenmitten der Roehre (Winkel 36 k Grad im lokalen Rohr-System)
    patches = [(1, 0.7, 0.3, 0.28), (3, 0.26, 0.2, 0.3), (4, 0.85, 0.24, 0.18), (6, 0.55, 0.2, 0.22), (8, 0.3, 0.26, 0.2),
               (9, 0.78, 0.2, 0.3), (0, 0.62, 0.3, 0.2), (2, 0.5, 0.28, 0.36), (5, 0.35, 0.3, 0.24), (7, 0.95, 0.26, 0.2),
               (1, 0.3, 0.24, 0.16), (4, 0.4, 0.3, 0.22), (6, 0.9, 0.22, 0.26), (9, 0.3, 0.24, 0.14), (3, 0.9, 0.3, 0.2),
               (8, 0.7, 0.3, 0.3), (0, 0.25, 0.22, 0.12), (2, 1.02, 0.24, 0.1)]
    prng = random.Random(9)
    for ai in range(10):          # mehr Rost: je Rohrflaeche 2-3 grosse Flecken, zum Maul hin dichter
        for _ in range(prng.choice((2, 3, 3))):
            y = prng.choice((prng.uniform(0.25, 1.1), prng.uniform(0.75, 1.12)))
            patches.append((ai, y, prng.uniform(0.2, 0.4), prng.uniform(0.12, 0.34)))
    for k, (ai, y, w, ln) in enumerate(patches):
        Mp = M @ Matrix.Rotation(math.radians(36 * ai), 4, 'Z')
        bxm(mb, Mp, (0.03, w, ln), 'rust', 2 + (k % 3), offset=(0.70 * math.cos(math.pi / 10) + 0.002, 0, y - 0.14))
    for k in range(7):            # Rost am Flanschrand (Stirnflaeche +Y, Ring r 0.72..0.86)
        a = TAU * k / 7 + 0.35
        bxm(mb, M @ Matrix.Rotation(a, 4, 'Z'), (0.14, 0.05, 0.06 + 0.02 * (k % 3)), 'rust', 2 + (k % 3),
            offset=(0.79, 0, 1.66 - 0.14))
    # Warnleuchte oben (Kappe + emissive Kuppel getrennt)
    lamp_x, lamp_y, lamp_z = cx, 0.62, cz + 0.72
    cyl(mb, (lamp_x, lamp_y, lamp_z), (lamp_x, lamp_y, lamp_z + 0.09), 0.14, 8, 'black')
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        bx(mb, (lamp_x + math.cos(a) * 0.12, lamp_y + math.sin(a) * 0.12, lamp_z + 0.2), (0.025, 0.025, 0.2), 'steel')
    bx(mb, (lamp_x, lamp_y, lamp_z + 0.32), (0.26, 0.26, 0.04), 'black')
    # Rutsche: Boden aus drei Brettern, Seitenwangen, Stuetzen
    top, low = Vector((0, 0.25, 1.05)), Vector((0, 3.35, 0.14))
    for k, (dx, sh) in enumerate([(-0.4, 3), (0.0, 4), (0.4, 2)]):
        a, b = top + Vector((dx, 0, 0)), low + Vector((dx, 0, 0))
        WC.beam(mb, a, b, 0.39, 0.07, 'wood', sh)
    for s in (-1, 1):
        a, b = top + Vector((s * 0.66, 0, 0.1)), low + Vector((s * 0.66, 0, 0.1))
        WC.beam(mb, a, b, 0.12, 0.26, 'wood_dark', 3)
        # Stuetzbock: senkrechter Pfosten + Strebe
        bx(mb, (s * 0.66, 0.45, 0.5), (0.14, 0.14, 1.0), 'wood', 3)
        WC.beam(mb, Vector((s * 0.66, 0.5, 0.15)), Vector((s * 0.66, 2.1, 0.62)), 0.1, 0.14, 'wood', 4)
        bx(mb, (s * 0.66, 2.1, 0.3), (0.14, 0.14, 0.6), 'wood', 3)
        bx(mb, (s * 0.66, 0.38, 0.62), (0.18, 0.04, 0.04), 'black')
    bx(mb, (0, 3.6, 0.04), (1.5, 0.55, 0.08), 'wood', 3)
    bx(mb, (0, 3.45, 0.1), (1.3, 0.1, 0.05), 'wood_dark', 2)
    # abgeplatzte Ecke am Rutschenende
    bx(mb, (0.55, 3.88, 0.02), (0.3, 0.1, 0.04), 'wood_dark', 3)
    glow = K.MB()
    cyl(glow, (lamp_x, lamp_y, lamp_z + 0.09), (lamp_x, lamp_y, lamp_z + 0.3), 0.12, 8, 'lamp_amber', emit=True)
    return spec('wood_chute_s1', [('chute', mb, None, None), ('lamp_glow', glow, None, None)], 2500,
                [('drop_point', (cx, 1.7, cz)), ('drop_end', (0.0, 3.45, 0.2))])


# ------------------------------------------------------------------ 2. Teleporter

def ring_pt(cy, cz, R, a):
    return Vector((R * math.sin(a), cy, cz + R * math.cos(a)))


def cable(mb, cy, cz, R, a0, a1, dy, dr, r, name, ph=0.0, n=10, wig=0.025):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        a = math.radians(a0 + (a1 - a0) * t)
        rr = R + dr + wig * math.sin(t * TAU * 1.5 + ph)
        yy = cy + dy + wig * math.cos(t * TAU * 1.5 + ph)
        pts.append(Vector((rr * math.sin(a), yy, cz + rr * math.cos(a))))
    tube(mb, pts, r, 5, name, 3)


def build_teleporter():
    rng = random.Random(5)
    base = K.MB()
    ring = K.MB()
    # Plattform: Warnstreifen-Rampe, Stahlplatte, Bolzen
    N = 24
    r0, z0, r1, z1 = 1.62, 0.0, 1.5, 0.17
    for k in range(N):
        a0, a1 = TAU * k / N, TAU * (k + 1) / N
        p = [(r0 * math.cos(a0), r0 * math.sin(a0), z0), (r0 * math.cos(a1), r0 * math.sin(a1), z0),
             (r1 * math.cos(a1), r1 * math.sin(a1), z1), (r1 * math.cos(a0), r1 * math.sin(a0), z1)]
        am = (a0 + a1) / 2
        fquad(base, p, C('signal', 3) if k % 2 == 0 else C('black'), (0.0, 0.0, 0.3))
    WC.lathe(base, (0, 0, 0), [(1.5, 0.17), (1.42, 0.22), (0, 0.22)], N, [C('steel', 2), C('steel', 4)],
             phase=0.0)
    for k in range(8):
        a = TAU * k / 8 + 0.2
        cyl(base, (1.28 * math.cos(a), 1.28 * math.sin(a), 0.22), (1.28 * math.cos(a), 1.28 * math.sin(a), 0.27),
            0.06, 6, 'black')
    for a in (0.5, 2.2):    # Plattennaehte
        seg_quad(base, (math.cos(a) * 0.1, math.sin(a) * 0.1), (math.cos(a) * 1.4, math.sin(a) * 1.4), 0.03,
                 0.224, C('coal_light'))
    # Akku links vorn
    bx(base, (-1.62, 0.55, 0.26), (0.72, 0.44, 0.52), 'werk_navy', 3)
    bx(base, (-1.62, 0.55, 0.55), (0.76, 0.48, 0.06), 'black')
    for s, nm in ((-1, 'red'), (1, 'black')):
        cyl(base, (-1.62 + s * 0.2, 0.55, 0.58), (-1.62 + s * 0.2, 0.55, 0.68), 0.055, 6, nm)
    WC.prism(base, [(-1.7, 0.785, 0.44), (-1.56, 0.785, 0.44), (-1.62, 0.785, 0.31), (-1.5, 0.785, 0.31),
                    (-1.72, 0.785, 0.1), (-1.64, 0.785, 0.26), (-1.78, 0.785, 0.26)], (0, 0.012, 0), 'signal')
    # Generator rechts vorn mit Rollkaefig
    bx(base, (1.62, 0.55, 0.32), (0.66, 0.54, 0.54), 'orange', 3)
    bx(base, (1.62, 0.55, 0.62), (0.7, 0.58, 0.05), 'orange_dark')
    for s in (-1, 1):
        for t in (-1, 1):
            bx(base, (1.62 + s * 0.33, 0.55 + t * 0.28, 0.36), (0.05, 0.05, 0.72), 'black')
        bx(base, (1.62 + s * 0.33, 0.55, 0.7), (0.05, 0.62, 0.05), 'black')
    bx(base, (1.62, 0.55 - 0.28, 0.7), (0.7, 0.05, 0.05), 'black')
    bx(base, (1.62, 0.55 + 0.28, 0.7), (0.7, 0.05, 0.05), 'black')
    for k in range(4):
        bx(base, (1.45, 0.835, 0.2 + k * 0.1), (0.3, 0.015, 0.045), 'black')
    cyl(base, (1.9, 0.55, 0.32), (1.94, 0.55, 0.32), 0.1, 8, 'black')
    # Kabel Akku -> Ring (rot/schwarz) und Generator -> Ring (orange)
    cy, cz, R = -0.45, 1.55, 1.2
    tube(base, [Vector((-1.82, 0.55, 0.68)), Vector((-1.9, 0.3, 1.0)), Vector((-1.45, -0.2, 0.7)),
                ring_pt(cy, cz, R, math.radians(238))], 0.035, 4, 'red')
    tube(base, [Vector((-1.42, 0.55, 0.68)), Vector((-1.2, 0.2, 1.3)), Vector((-1.2, -0.3, 0.8)),
                ring_pt(cy, cz, R, math.radians(244))], 0.035, 4, 'black')
    tube(base, [Vector((1.9, 0.55, 0.45)), Vector((1.85, 0.0, 0.3)), Vector((1.4, -0.3, 0.55)),
                ring_pt(cy, cz, R, math.radians(118))], 0.04, 4, 'orange')
    # Ring: Rohr (Bogen 14..346 Grad, oben deckt der Kasten die Luecke)
    pts = [ring_pt(cy, cz, R, math.radians(14 + (346 - 14) * i / 18)) for i in range(19)]
    K.add_tube(ring, pts, [0.15] * 19, 6,
               lambda k, i: C('rust', 3) if i in (2, 3, 8, 12, 13) else C('steel', 2 + (i % 2)),
               cap_cell=C('black'), cap_start_cell=C('black'))
    # Bauteile am Ring: Steuerkasten oben, rostiges Blech, Ventilrad, Warnkasten, Klemmen
    bx(ring, (0, cy, cz + R + 0.02), (0.56, 0.34, 0.3), 'steel', 4)
    for k in range(3):
        bx(ring, (0, cy + 0.175, cz + R - 0.05 + k * 0.07), (0.3, 0.015, 0.035), 'black')
    cyl(ring, (0, cy, cz + R + 0.17), (0, cy, cz + R + 0.3), 0.025, 6, 'orange')
    for ang, size, nm, sh in ((330, (0.34, 0.36, 0.1), 'orange_dark', 3), (30, (0.3, 0.3, 0.12), 'rust', 3)):
        a = math.radians(ang)
        pp = ring_pt(cy, cz, R, a) + Vector((0, 0.04, 0))
        Mt = K.frame_matrix(pp, Vector((math.cos(a), 0, -math.sin(a))), x_hint=(0, 1, 0))
        KK.box_m(ring, Mt, size, nm, sh, bevel=0)
    # Ventilrad (rostig) vorn rechts
    a = math.radians(100)
    pp = ring_pt(cy, cz, R, a)
    cyl(ring, pp + Vector((0, 0.1, 0)), pp + Vector((0, 0.26, 0)), 0.22, 10, 'rust', 2)
    cyl(ring, pp + Vector((0, 0.26, 0)), pp + Vector((0, 0.32, 0)), 0.07, 6, 'rust', 4)
    for k in range(4):
        ka = TAU * k / 4 + 0.4
        bx(ring, pp + Vector((math.cos(ka) * 0.22, 0.27, math.sin(ka) * 0.22)), (0.09, 0.04, 0.09), 'rust', 3)
    # Warnkasten unten rechts
    a = math.radians(138)
    pp = ring_pt(cy, cz, R, a)
    bx(ring, pp + Vector((0, 0.04, 0)), (0.3, 0.26, 0.3), 'steel', 3)
    c0 = pp + Vector((0, 0.18, -0.02))
    WC.prism(ring, [c0 + Vector((-0.1, 0, -0.07)), c0 + Vector((0.1, 0, -0.07)), c0 + Vector((0, 0, 0.1))],
             (0, 0.012, 0), 'orange')
    # Klemmen (creme)
    for ang in (58, 158, 252, 300):
        a = math.radians(ang)
        pp = ring_pt(cy, cz, R, a)
        Mt = K.frame_matrix(pp, Vector((math.cos(a), 0, -math.sin(a))), x_hint=(0, 1, 0))
        KK.box_m(ring, Mt, (0.4, 0.1, 0.42), 'cream', 3, bevel=0)
    # Kabelstraenge vorn und hinten
    for dy in (0.15, -0.15):
        for j, (nm, a0, a1, dr, rr, ph) in enumerate([('werk_green', 195, 332, -0.02, 0.075, 0.0),
                                                       ('werk_green_dark', 200, 330, 0.08, 0.065, 1.0),
                                                       ('orange', 28, 150, 0.03, 0.05, 0.5),
                                                       ('blue', 40, 190, 0.1, 0.045, 2.0)]):
            cable(ring, cy, cz, R, a0, a1, dy * 0.8, dr, rr, nm, ph if dy > 0 else ph + 2)
    # emissive Teile
    rg = K.MB()
    pts = [ring_pt(cy + 0.03, cz, R - 0.2, math.radians(10 + 340 * i / 24)) for i in range(25)]
    tube(rg, pts, 0.045, 4, 'cyan_glow', 3, emit=True)
    pg = K.MB()
    n = 24
    for k in range(n):
        a0, a1 = TAU * k / n, TAU * (k + 1) / n
        p = [(0.62 * math.cos(a0), 0.62 * math.sin(a0), 0.226), (0.62 * math.cos(a1), 0.62 * math.sin(a1), 0.226),
             (0.8 * math.cos(a1), 0.8 * math.sin(a1), 0.226), (0.8 * math.cos(a0), 0.8 * math.sin(a0), 0.226)]
        fquad(pg, p, C('cyan_glow', emit=True), (0, 0, 0))
    piv = (0.0, cy, cz)
    return spec('teleporter_s1', [('base', base, None, None), ('ring', ring, piv, None), ('ring_glow', rg, piv, None),
                                  ('pad_glow', pg, None, None)], 2500,
                [('stand', (0, 0.0, 0.23)), ('portal', (0, cy, cz))])


# ------------------------------------------------------------------ 3. Kartentisch

def map_surface_builder():
    """Kartenblatt (Quad, UV 0..1) mit kleiner generierter Karten-Textur (eigenes Material map_paper)."""
    import numpy as np

    def build():
        rng = np.random.RandomState(7)
        W, Hh = 96, 64
        img = np.zeros((Hh, W, 3), dtype=np.float32)
        paper = np.array([0.95, 0.9, 0.76])
        img[:] = paper
        seeds = rng.rand(26, 2) * [W, Hh]
        kind = rng.rand(26)
        yy, xx = np.mgrid[0:Hh, 0:W]
        d = (xx[..., None] - seeds[:, 0]) ** 2 + ((yy[..., None] - seeds[:, 1]) * 1.2) ** 2
        cell = d.argmin(-1)
        cols = {0: np.array([0.36, 0.55, 0.26]), 1: np.array([0.47, 0.66, 0.34]), 2: np.array([0.78, 0.8, 0.56]),
                3: np.array([0.3, 0.46, 0.22])}
        for i in range(26):
            k = 0 if kind[i] < 0.35 else 1 if kind[i] < 0.6 else 2 if kind[i] < 0.8 else 3
            img[cell == i] = cols[k] if kind[i] < 0.92 else paper
        # Fluss (Sinus) quer ueber die Karte
        for x in range(W):
            yc = int(Hh * 0.55 + math.sin(x / 11.0) * 8 + math.sin(x / 4.5) * 1.5)
            img[max(0, yc - 2):yc + 2, x] = (0.3, 0.55, 0.82)
        # Papierrand und Faltlinien
        img[:3, :] = paper
        img[-3:, :] = paper
        img[:, :3] = paper
        img[:, -3:] = paper
        img[:, W // 3] *= 0.92
        img[:, 2 * W // 3] *= 0.92
        img[Hh // 2, :] *= 0.95
        px = np.ones((Hh, W, 4), dtype=np.float32)
        px[..., :3] = img
        im = bpy.data.images.new('map_paper', W, Hh, alpha=False)
        im.pixels[:] = px.ravel()
        im.pack()
        mat = K.make_material('map_paper', im)
        hw, hd, z = 0.74, 0.44, 0.9255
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
    return build


def build_table():
    mb = K.MB()
    top_z = 0.92
    # Platte: drei Bretter + zwei Querleisten
    for k, (y, sh) in enumerate([(-0.36, 3), (0.0, 4), (0.36, 2)]):
        bx(mb, (0, y, top_z - 0.05), (1.9, 0.35, 0.1), 'wood', sh)
    for s in (-1, 1):
        bx(mb, (s * 0.8, 0, top_z - 0.15), (0.14, 1.0, 0.1), 'wood_dark', 3)
    # Boecke
    for sx in (-1, 1):
        x0 = sx * 0.62
        bx(mb, (x0, 0, top_z - 0.27), (0.14, 0.95, 0.13), 'wood', 4)
        for sy in (-1, 1):
            y = sy * 0.42
            for sl in (-1, 1):
                WC.beam(mb, Vector((x0 + sl * 0.06, y, top_z - 0.2)), Vector((x0 + sl * 0.34, y + sy * 0.04, 0.0)),
                        0.12, 0.12, 'wood', 3, x_hint=(0, 1, 0))
            bx(mb, (x0, y + sy * 0.02, 0.3), (0.62, 0.07, 0.08), 'wood_dark', 3)
            for sl in (-1, 1):
                bx(mb, (x0 + sl * 0.17, y + sy * 0.07, 0.32), (0.07, 0.04, 0.07), 'werk_navy')
    # Lampe: Fuss, zwei Arme, Schirm (Kegel), Birne emissiv
    lx, ly = 0.78, -0.3
    z0 = top_z + 0.005
    cyl(mb, (lx, ly, z0), (lx, ly, z0 + 0.04), 0.1, 8, 'werk_green_dark')
    j1 = Vector((lx - 0.02, ly + 0.03, z0 + 0.3))
    j2 = Vector((lx - 0.2, ly + 0.04, z0 + 0.44))
    tube(mb, [Vector((lx, ly, z0 + 0.04)), j1], 0.02, 5, 'werk_green')
    tube(mb, [j1, j2], 0.02, 5, 'werk_green')
    cyl(mb, j2 + Vector((-0.02, 0, 0.05)), j2 + Vector((0.03, 0, -0.1)), 0.035, 8, 'werk_green', r2=0.11, cap=False)
    cyl(mb, j2 + Vector((-0.02, 0, 0.05)), j2 + Vector((-0.02, 0, 0.07)), 0.035, 8, 'werk_green')
    bx(mb, j2 + Vector((0.03, 0.0, -0.1)), (0.09, 0.09, 0.03), 'lamp_amber', emit=True)
    # Becher links hinten
    mx, my = -0.72, -0.26
    Mm = (mx, my, z0)
    WC.lathe(mb, Mm, [(0.075, 0.0), (0.075, 0.115), (0.058, 0.115), (0.058, 0.02), (0, 0.02)], 8,
             [C('werk_navy'), C('cream'), C('werk_navy', 2), C('coffee')], phase=math.pi / 8)
    bx(mb, (mx - 0.09, my, z0 + 0.06), (0.04, 0.04, 0.08), 'werk_navy')
    bx(mb, (mx - 0.1, my, z0 + 0.1), (0.05, 0.04, 0.03), 'werk_navy')
    # Steine auf den Kartenecken, Pins
    for (sx, sy, rr) in ((-0.62, 0.36, 0.08), (0.66, 0.34, 0.09), (-0.58, -0.35, 0.07), (0.6, -0.36, 0.07)):
        cyl(mb, (sx, sy, z0 + 0.005), (sx, sy, z0 + 0.05), rr, 6, 'concrete', 3, r2=rr * 0.7)
    for px_, py_, nm in ((-0.2, 0.04, 'red'), (0.25, -0.05, 'blue'), (0.05, -0.16, 'glow'), (0.42, 0.12, 'red')):
        cyl(mb, (px_, py_, z0 + 0.005), (px_, py_, z0 + 0.075), 0.007, 4, 'chain')
        bx(mb, (px_, py_, z0 + 0.085), (0.035, 0.035, 0.035), nm)
    # Karte als Rolle an das rechte Bein gelehnt
    ax, ay = 1.03, 0.12
    a, b = Vector((ax, ay, 0.03)), Vector((ax - 0.07, ay + 0.0, 0.78))
    cyl(mb, a, b, 0.09, 8, 'cream', 4)
    for t in (0.22, 0.7):
        pa = a.lerp(b, t)
        cyl(mb, pa, pa + Vector((-0.01, 0, 0.07)), 0.1, 8, 'wood_dark')
    cyl(mb, a.lerp(b, 0.45), a.lerp(b, 0.55), 0.095, 8, 'leaf')
    return spec('map_table_s1', [('table', mb, None, None), ('map_surface', map_surface_builder(), None, None)], 2500,
                [('map_center', (0, 0, top_z + 0.01))])


# ------------------------------------------------------------------ 4. Kit-Module

def build_floor():
    mb = K.MB()
    rng = random.Random(21)
    bx(mb, (0, 0, -0.1), (4.0, 4.0, 0.2), 'concrete', 3)
    z = 0.006
    yel = C('road_yellow')
    for sgn in (-1, 1):   # Randlinien (je halbe Breite, Nachbarmodule ergaenzen zur vollen)
        dashed(mb, (-2, sgn * 1.975, 0), (2, sgn * 1.975, 0), 0.05, z, rng, yel, 0.9)
        dashed(mb, (sgn * 1.975, -2, 0), (sgn * 1.975, 2, 0), 0.05, z, rng, yel, 0.9)
    dashed(mb, (-2, 0, 0), (2, 0, 0), 0.1, z, rng, yel, 0.85)
    dashed(mb, (0, -2, 0), (0, 2, 0), 0.1, z, rng, yel, 0.85)
    dark = C('concrete', 1)
    for pts in (((-1.6, 1.3), (-1.2, 1.0), (-0.9, 1.2), (-0.4, 0.8)),
                ((1.4, -1.6), (1.0, -1.2), (1.2, -0.7), (0.7, -0.4)),
                ((0.3, 1.8), (0.6, 1.4), (0.5, 1.0))):
        for p, q in zip(pts, pts[1:]):
            seg_quad(mb, p, q, 0.035, z + 0.002, dark)
    up_poly(mb, [(-1.2, -1.3), (-0.8, -1.4), (-0.5, -1.1), (-0.7, -0.8), (-1.1, -0.9)], z + 0.001, C('concrete', 2))
    up_poly(mb, [(0.9, 1.2), (1.5, 1.1), (1.7, 1.6), (1.1, 1.8)], z + 0.001, C('concrete', 5))
    return spec('base_s1_floor', [('base_s1_floor', mb, None, None)], 300)


SP_WALL = (0.0, 0.06, 0.13, 0.21, 0.3, 0.42, 0.56, 1.0)


def wall_skin(mb, rng, x0, x1, z0, z1, period=0.67, ribs='V', p_rust=0.5, splits=None):
    w, h = x1 - x0, z1 - z0
    sp = splits or SP_WALL
    corr(mb, Matrix.Translation(((x0 + x1) / 2, 0.0, z0)), w, h, 0.12, period, rusty(rng, sp, p_rust), ribs, sp)


def back_plate(mb, x0, x1, z0, z1, cell=None):
    fquad(mb, [(x0, -0.1, z0), (x0, -0.1, z1), (x1, -0.1, z1), (x1, -0.1, z0)], cell or C('blech_dark'),
          ((x0 + x1) / 2, 0.6, (z0 + z1) / 2))


def patch(mb, pts, cell):
    """Aufgesetztes Flickblech auf dem Wellblech (Flaeche vor den Rippen, +Y)."""
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)
    fquad(mb, [(x, 0.118, z) for x, z in pts], cell, (cx, -1.0, cz))


def build_wall():
    mb = K.MB()
    rng = random.Random(31)
    wall_skin(mb, rng, -2.0, 2.0, 0.25, 2.8)
    back_plate(mb, -2.0, 2.0, 0.25, 2.8)
    bx(mb, (0, 0.01, 2.9), (4.0, 0.26, 0.2), 'werk_navy', 3)
    bx(mb, (0, 0.0, 0.125), (4.0, 0.26, 0.25), 'concrete', 3)
    patch(mb, [(-1.4, 1.5), (-0.8, 1.55), (-0.75, 1.95), (-1.35, 1.9)], C('blech_light'))
    bx(mb, (-0.5, 0.12, 1.55), (0.1, 0.05, 0.8), 'wood', 3)
    bx(mb, (-0.1, 0.12, 1.65), (0.1, 0.05, 0.6), 'wood_dark', 3)
    return spec('base_s1_wall', [('base_s1_wall', mb, None, None)], 300)


def build_wall_gate():
    mb = K.MB()
    rng = random.Random(33)
    ow, oh = 2.4, 2.4
    for s in (-1, 1):
        cxp = s * (ow / 2 + 0.14 + 0.26)
        x0, x1 = sorted((s * (ow / 2 + 0.28), s * 2.0))
        wall_skin(mb, rng, x0, x1, 0.25, oh + 0.15, period=0.52, splits=(0.0, 0.2, 0.5, 1.0))
        back_plate(mb, x0, x1, 0.25, oh + 0.15)
        bx(mb, (s * (ow / 2 + 0.14), 0.0, (oh + 0.15) / 2), (0.28, 0.3, oh + 0.15), 'werk_navy', 3)
        bx(mb, (s * 1.6, 0.0, 0.125), (0.8, 0.26, 0.25), 'concrete', 3)
        bx(mb, (s * (ow / 2 + 0.05), 0.0, 0.03), (0.1, 0.3, 0.06), 'concrete', 4)
        del cxp
    wall_skin(mb, rng, -2.0, 2.0, oh + 0.15, 2.8, period=0.67, splits=(0.0, 1.0))
    back_plate(mb, -2.0, 2.0, oh + 0.15, 2.8)
    bx(mb, (0, 0.0, oh + 0.075), (ow + 0.56, 0.3, 0.15), 'werk_navy', 3)
    bx(mb, (0, 0.01, 2.9), (4.0, 0.26, 0.2), 'werk_navy', 3)
    bx(mb, (0, 0.14, 2.68), (2.6, 0.03, 0.08), 'werk_orange', 3)
    bx(mb, (0, 0.0, 0.03), (ow, 0.4, 0.06), 'concrete', 4)
    # Warnlampe ueber dem Tor
    bx(mb, (0, 0.2, 2.68), (0.22, 0.12, 0.2), 'black')
    bx(mb, (0, 0.27, 2.68), (0.15, 0.03, 0.13), 'red', emit=True)
    return spec('base_s1_wall_gate', [('base_s1_wall_gate', mb, None, None)], 300)


def build_corner():
    mb = K.MB()
    bx(mb, (0, 0, 0.12), (0.72, 0.72, 0.24), 'concrete', 3)
    bx(mb, (0, 0, 1.62), (0.5, 0.5, 2.76), 'werk_navy', 3)
    bx(mb, (0, 0, 2.9), (0.56, 0.56, 0.2), 'werk_navy', 4)
    bx(mb, (0, 0, 2.5), (0.54, 0.54, 0.12), 'werk_orange', 3)
    rng = random.Random(77)
    for sx, sy in ((1, 0), (0, 1), (-1, 0), (0, -1)):   # Rostfahnen von unten (schmal, unterschiedlich hoch)
        for u, wd, hh in ((-0.12, 0.07, rng.uniform(0.5, 1.0)), (0.02, 0.12, rng.uniform(0.25, 0.6)),
                          (0.14, 0.05, rng.uniform(0.3, 0.9))):
            sz = (0.02, wd, hh) if sx else (wd, 0.02, hh)
            pos = (sx * 0.255, u, 0.26 + hh / 2) if sx else (u, sy * 0.255, 0.26 + hh / 2)
            bx(mb, pos, sz, 'rust', 2 + rng.choice((0, 1, 2)))
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, (sx * 0.29, sy * 0.29, 0.3), (0.06, 0.06, 0.08), 'black')
    return spec('base_s1_corner', [('base_s1_corner', mb, None, None)], 300)


def build_pillar():
    mb = K.MB()
    bx(mb, (0, 0, 0.1), (0.6, 0.6, 0.2), 'concrete', 3)
    bx(mb, (0, 0, 1.55), (0.3, 0.3, 2.7), 'steel', 3)
    for k in range(4):
        bx(mb, (0, 0, 0.3 + k * 0.15), (0.34, 0.34, 0.15), 'signal' if k % 2 == 0 else 'black', 3)
    bx(mb, (0, 0, 2.9), (0.64, 0.64, 0.1), 'wood_dark', 3)
    for s in (-1, 1):
        WC.beam(mb, Vector((s * 0.15, 0, 2.5)), Vector((s * 0.4, 0, 2.86)), 0.1, 0.12, 'wood', 3, x_hint=(0, 1, 0))
        bx(mb, (s * 0.33, 0.0, 2.97), (0.08, 0.08, 0.05), 'black')
    bx(mb, (0.16, 0, 1.2), (0.02, 0.2, 0.4), 'rust', 3)
    return spec('base_s1_pillar', [('base_s1_pillar', mb, None, None)], 300)


def build_roof():
    mb = K.MB()
    rng = random.Random(41)
    R = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    M = Matrix.Translation((0, -2, 3.2)) @ R
    corr(mb, M, 4.0, 4.0, 0.1, 0.5, rusty(rng, (0.0, 0.33, 0.66, 1.0), 0.45), 'V', (0.0, 0.33, 0.66, 1.0))
    fquad(mb, [(-2, -2, 3.2), (-2, 2, 3.2), (2, 2, 3.2), (2, -2, 3.2)], C('blech_dark'), (0, 0, 4))
    fquad(mb, [(-2, -2, 3.2), (2, -2, 3.2), (2, 2, 3.2), (-2, 2, 3.2)], C('blech_dark'), (0, 0, 2))
    for y in (-1.5, 0.0, 1.5):
        bx(mb, (0, y, 3.1), (4.0, 0.16, 0.2), 'werk_navy', 3)
    for x in (-1.9, 1.9):
        bx(mb, (x, 0, 3.1), (0.2, 4.0, 0.2), 'werk_navy', 2)
    # Flickplane oben
    fquad(mb, [(-1.0, -0.8, 3.322), (0.4, -0.8, 3.33), (0.5, 0.5, 3.322), (-0.9, 0.7, 3.33)], C('tarp_blue', 3),
          (0, 0, 2.0))
    return spec('base_s1_roof', [('base_s1_roof', mb, None, None)], 300)


def build_door():
    rng = random.Random(51)
    parts = []
    for name, s in (('door_l', -1), ('door_r', 1)):
        mb = K.MB()
        w = 1.17
        cx = s * (0.015 + w / 2)
        z0, hh = 0.07, 2.33
        sp = (0.0, 0.33, 0.67, 1.0)
        corr(mb, Matrix.Translation((cx, 0.02, z0)), w, hh, 0.05, 0.39, rusty(rng, sp, 0.5, ribs='H'), 'H', sp)
        corr(mb, Matrix.Translation((cx, -0.02, z0)) @ Matrix.Rotation(math.pi, 4, 'Z'), w, hh, 0.05, 0.8,
             rusty(rng, (0.0, 1.0), 0.5, ribs='H'), 'H', (0.0, 1.0))
        bx(mb, (s * (0.015 + w), 0.0, z0 + hh / 2), (0.08, 0.14, hh), 'werk_navy', 3)
        bx(mb, (cx, 0.0, z0 + hh + 0.03), (w, 0.14, 0.06), 'werk_navy', 3)
        parts.append((name, mb, (s * 1.2, 0.0, 0.0), None))
    lock = K.MB()
    for sgn in (-1, 1):
        a = Vector((sgn * 1.0, 0.13, 2.1))
        b = Vector((-sgn * 1.0, 0.13, 0.5))
        tube(lock, [a, (a + b) / 2 + Vector((0, 0, -0.12)), b], 0.03, 4, 'chain', 3)
        bx(lock, a + Vector((0, -0.03, 0)), (0.1, 0.06, 0.1), 'black')
    bx(lock, (0, 0.17, 1.28), (0.16, 0.08, 0.13), 'gold', 3)
    bx(lock, (0, 0.17, 1.38), (0.1, 0.05, 0.1), 'chain')
    parts.append(('chain_lock', lock, None, None))
    return spec('room_door_s1', parts, 300)


# ------------------------------------------------------------------ 5. Deko

def build_tarp():
    mb = K.MB()
    rng = random.Random(61)
    cols, rows = 5, 4
    wd, ht = 1.7, 1.4
    grid = []
    for r in range(rows):
        row = []
        for c in range(cols):
            x = -wd / 2 + wd * c / (cols - 1)
            z = ht * r / (rows - 1)
            y = 0.05 + rng.uniform(0.0, 0.07) * (1 if 0 < c < cols - 1 else 0.4)
            if r == 0:
                z = rng.uniform(0.0, 0.2)
            row.append(Vector((x, y, z)))
        grid.append(row)
    ids = [[mb.vert(p) for p in row] for row in grid]
    ids_b = [[mb.vert(p - Vector((0, 0.006, 0))) for p in row] for row in grid]
    for r in range(rows - 1):
        for c in range(cols - 1):
            q = [(r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c)]
            for tri in ([q[0], q[1], q[2]], [q[0], q[2], q[3]]):
                pts = [mb.v[ids[a][b]] for a, b in tri]
                n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
                cell = C('tarp_blue', max(1, min(6, 3 + int(round(n.x * 6)) + rng.choice((0, 0, 1)))))
                mb.face([ids[a][b] for a, b in tri], cell, False, inside=(pts[0].x, -1.0, pts[0].z))
                mb.face([ids_b[a][b] for a, b in tri], C('tarp_blue', 1), False,
                        inside=(pts[0].x, 1.0, pts[0].z))
    bx(mb, (0, 0.06, ht + 0.03), (wd + 0.1, 0.06, 0.08), 'wood', 3)
    for c in (0, cols - 1):
        bx(mb, (-wd / 2 + wd * c / (cols - 1), 0.1, ht - 0.12), (0.06, 0.03, 0.06), 'black')
    return spec('base_s1_tarp', [('base_s1_tarp', mb, None, None)], 400)


def build_bucket():
    mb = K.MB()
    WC.lathe(mb, (0, 0, 0), [(0.16, 0.0), (0.2, 0.3), (0.185, 0.3), (0.185, 0.2), (0, 0.2)], 10,
             [C('blech'), C('steel', 5), C('blech_dark'), C('water')], phase=math.pi / 10)
    cyl(mb, (0, 0, 0.1), (0, 0, 0.13), 0.185, 10, 'steel', 2)
    pts = [Vector((-0.2 * math.cos(t * math.pi), 0, 0.28 + 0.22 * math.sin(t * math.pi))) for t in
           (0, 0.2, 0.4, 0.5, 0.6, 0.8, 1.0)]
    tube(mb, pts, 0.014, 4, 'chain')
    return spec('base_s1_bucket', [('base_s1_bucket', mb, None, None)], 400)


def build_tube_light():
    mb = K.MB()
    bx(mb, (0, 0, 0.05), (1.3, 0.2, 0.1), 'werk_green_dark', 3)
    bx(mb, (0, 0, 0.1), (1.34, 0.24, 0.04), 'rust', 3)
    for s in (-1, 1):
        bx(mb, (s * 0.62, 0, -0.03), (0.06, 0.2, 0.1), 'black')
        for k in range(3):
            bx(mb, (s * 0.62 + (k - 1) * 0.0, (k - 1) * 0.07, 0.15), (0.05, 0.05, 0.04), 'black')
        tube(mb, [Vector((s * 0.55, 0, 0.13)), Vector((s * 0.55, 0.02, 0.4)), Vector((s * 0.55, -0.02, 0.7)),
                  Vector((s * 0.55, 0, 1.0))], 0.015, 4, 'chain')
    for s in (-1, 1):
        bx(mb, (s * 0.2, 0.1, -0.0), (0.02, 0.02, 0.12), 'steel')
    glow = K.MB()
    cyl(glow, (-0.55, 0, -0.04), (0.55, 0, -0.04), 0.035, 6, 'light', emit=True)
    return spec('base_s1_tube_light', [('housing', mb, None, None), ('light_tube', glow, None, None)], 400)


def build_barrel():
    mb = K.MB()
    r = 0.3
    WC.cylinder(mb, (0, 0, 0), (0, 0, 0.9), r, 12, 'container_blue', 3)
    for z in (0.2, 0.7):
        WC.cylinder(mb, (0, 0, z - 0.03), (0, 0, z + 0.03), r + 0.02, 12, 'container_blue', 2)
    WC.cylinder(mb, (0, 0, 0.9), (0, 0, 0.93), r - 0.04, 12, 'steel', 3)
    cyl(mb, (0.1, 0.08, 0.93), (0.1, 0.08, 0.97), 0.045, 6, 'black')
    for k, (ang, zz, w, hh) in enumerate([(30, 0.45, 0.2, 0.3), (160, 0.3, 0.16, 0.22), (250, 0.6, 0.2, 0.18),
                                          (330, 0.5, 0.14, 0.24)]):
        a = math.radians(ang)
        Mp = Matrix.Translation((0, 0, zz)) @ Matrix.Rotation(a, 4, 'Z')
        KK.box_m(mb, Mp, (0.02, w, hh), 'rust', 3 + (k % 2), bevel=0, offset=(r * math.cos(math.pi / 12) + 0.005, 0, 0))
    return spec('base_s1_barrel', [('base_s1_barrel', mb, None, None)], 400)


def build_crate():
    mb = K.MB()
    s = 0.7
    bx(mb, (0, 0, s / 2), (s - 0.02, s - 0.02, s - 0.02), 'wood_light', 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, (sx * (s / 2 - 0.04), sy * (s / 2 - 0.04), s / 2), (0.09, 0.09, s), 'wood_dark', 3)
    for z in (0.045, s - 0.045):
        for sy in (-1, 1):
            bx(mb, (0, sy * (s / 2 - 0.04), z), (s, 0.08, 0.09), 'wood', 3)
        for sx in (-1, 1):
            bx(mb, (sx * (s / 2 - 0.04), 0, z), (0.08, s, 0.09), 'wood', 3)
    for sy in (-1, 1):
        WC.beam(mb, Vector((-0.28, sy * (s / 2 + 0.005), 0.1)), Vector((0.28, sy * (s / 2 + 0.005), s - 0.1)), 0.09,
                0.025, 'wood', 4, x_hint=(0, 1, 0))
    for sx in (-1, 1):
        WC.beam(mb, Vector((sx * (s / 2 + 0.005), -0.28, 0.1)), Vector((sx * (s / 2 + 0.005), 0.28, s - 0.1)), 0.09,
                0.025, 'wood', 4, x_hint=(1, 0, 0))
    return spec('base_s1_crate', [('base_s1_crate', mb, None, None)], 400)


def build_pallet():
    mb = K.MB()
    for y in (-0.34, 0.0, 0.34):
        bx(mb, (0, y, 0.05), (1.2, 0.1, 0.1), 'wood', 3)
    for k in range(3):
        bx(mb, (-0.54 + k * 0.54, 0.0, 0.11), (0.1, 0.8, 0.02), 'wood_dark', 3)
    for k in range(5):
        bx(mb, (-0.5 + k * 0.25, 0.0, 0.135), (0.14, 0.8, 0.03), 'wood', 3 + (k % 2))
    return spec('base_s1_pallet', [('base_s1_pallet', mb, None, None)], 400)


BUILDERS = [build_chute, build_teleporter, build_table, build_floor, build_wall, build_wall_gate, build_corner,
            build_pillar, build_roof, build_door, build_tarp, build_bucket, build_tube_light, build_barrel,
            build_crate, build_pallet]

if __name__ == '__main__':
    argv = (sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []) + ['nopreview']
    WC.run_all(BUILDERS, DIR, 'base_a1', argv=argv)
    print('DONE')
