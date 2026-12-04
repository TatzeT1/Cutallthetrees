"""KAHLSCHLAG – Kette L: Holzannahme, Saegewerk, Lager klein und Verkaufsstelle nach den
Referenzblaettern docs/art/ref/<ordner>/sheet.png (2026-12-04). Eigene Arbeit, CC0.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_chain_l.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/factory/{intake,sawmill,storage_box,sell_point}.glb + <id>_far.glb und traegt sie in
assets/models/factory/manifest.json ein (Konventionen wie werk_factory.py: Front = +Y, 1 Feld = 2 m,
Oeffnungen auf Bandhoehe 0,8 m, Empty genau auf der Feldgrenze).

Ersetzt die frueheren Bauten intake/sawmill (werk_factory.py) und storage_box (werk_factory_f3.py).
Erhalten bleiben Grundflaeche, Ursprung, Empties (Ports) und Node-Namen:
  intake:      intake_body, grate (Bone grate, Action work = Ruetteln), out_main/out_left/out_side
  sawmill:     sawmill_body, saw_blade an Bone saw (Pivot (-1, 0, 0.75), Achse X), Actions work/idle, in/out_main/out_side
  storage_box: storage_box_body ohne Armatur, in/out_main
  sell_point:  neu (Grundflaeche wie dock: 2 x 1 Felder), sell_point_body, Empty in;
               2026-12-04 als Marktstand mit Preisschild, Kasse, Waage und Annahme-Rutsche neu gebaut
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

GREEN, GREEN_D, GREEN_L = 'werk_green', 'werk_green_dark', 'werk_green_light'
ORANGE, NAVY, NAVY_L = 'werk_orange', 'werk_navy', 'werk_navy_light'


def b(mb, c, s, name, base=3, emit=False):
    box(mb, c, s, name, base, bevel=0, emit=emit)


def bm(mb, M, s, name, offset=(0, 0, 0), base=3, emit=False):
    KK.box_m(mb, M, s, name, base, bevel=0, offset=offset, emit=emit)


def quad(mb, pts, name, normal):
    """Einzelne Flaeche (2 Dreiecke), Normale ungefaehr `normal`."""
    c = sum((Vector(p) for p in pts), Vector()) / len(pts)
    W.quad(mb, pts, C(name), c - Vector(normal))


def mouth(mb, center, facing, w=0.9, h=0.7, depth=0.42, t=0.1):
    """Oranger Schacht-Mund (Referenz: kantiges Rechteckrohr), Vorderkante auf `center` (Feldgrenze),
    Rohr nach innen. Innen schwarz, unten ein Warnstreifen."""
    M = Matrix.Translation(Vector(center)) @ Matrix.Rotation(ROT[facing], 4, 'Z')
    bm(mb, M, (w, 0.04, h), 'black', offset=(0, -depth + 0.02, 0))
    for s in (-1, 1):
        bm(mb, M, (w + 2 * t, depth, t), ORANGE, offset=(0, -depth / 2, s * (h / 2 + t / 2)))
        bm(mb, M, (t, depth, h), ORANGE, offset=(s * (w / 2 + t / 2), -depth / 2, 0))
    for k in range(4):
        bm(mb, M, (w / 4, 0.02, 0.03), 'signal' if k % 2 == 0 else 'black',
           offset=(-w / 2 + w / 4 * (k + 0.5), -0.012, -h / 2 + 0.016), base=4 if k % 2 == 0 else 3)


def bolts(mb, pts, z=0.1, s=0.12, h=0.06):
    for x, y in pts:
        W.cylinder(mb, (x, y, z), (x, y, z + h), s / 2, 6, NAVY)


def log(mb, a, c, r, sides=7):
    W.cylinder(mb, a, c, r, sides, 'bark_light', cap_name='debarked_end')


def roller_belt(mb, a, c, z=Z, width=0.9, pitch=0.2, legs=True, rail=GREEN, roller=NAVY, trim=None):
    """Rollenbahn von a nach c (XY) auf Hoehe z: zwei Seitenwangen, Rollen quer."""
    a3, c3 = Vector((a[0], a[1], z)), Vector((c[0], c[1], z))
    d = c3 - a3
    side = d.normalized().cross(Vector((0, 0, 1)))
    M = K.frame_matrix((a3 + c3) / 2, d, side)
    for s in (-1, 1):
        bm(mb, M, (0.08, d.length, 0.22), rail, offset=(s * (width / 2 + 0.04), 0, -0.07))
        if trim:
            bm(mb, M, (0.09, d.length * 0.98, 0.04), trim, offset=(s * (width / 2 + 0.045), 0, 0.06))
    n = max(2, int(d.length / pitch))
    for k in range(n):
        p = a3.lerp(c3, (k + 0.5) / n) - Vector((0, 0, 0.05))
        W.cylinder(mb, p - side * width / 2, p + side * width / 2, 0.075, 6, roller, cap=False)
    if legs:
        for t in (0.15, 0.85):
            p = a3.lerp(c3, t)
            for s in (-1, 1):
                q = p + side * s * (width / 2 + 0.04)
                b(mb, (q.x, q.y, (z - 0.17) / 2), (0.08, 0.08, z - 0.17), NAVY)


def digits(mb, M, n, y, h=0.16, w=0.09, col='glow'):
    """`n` Ziffern "0" als Segment-Rahmen (je 4 Flaechen) auf der lokalen Ebene y (Normale +y)."""
    t = h * 0.16
    x0 = -(n - 1) * w * 0.7
    for k in range(n):
        cx = x0 + k * w * 1.4
        for (ox, oz, sx, sz) in ((0, h / 2 - t / 2, w, t), (0, -h / 2 + t / 2, w, t),
                                 (-w / 2 + t / 2, 0, t, h), (w / 2 - t / 2, 0, t, h)):
            pts = [M @ Vector((cx + ox + dx * sx / 2, y, oz + dz * sz / 2))
                   for dx, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            nrm = (M.to_3x3() @ Vector((0, 1, 0)))
            c = sum(pts, Vector()) / 4
            W.quad(mb, pts, C(col, emit=True), c - nrm)


# ------------------------------------------------------------------ Holzannahme (2 x 2)

def hopper(mb, top, bot, ztop, zbot, out_col=GREEN, in_col=GREEN_D):
    """Umgekehrter Pyramidenstumpf: Aussen- und Innenhaut (Rechtecke [(x,y) x4], gegen den Uhrzeigersinn)."""
    ax = sum((Vector((x, y, 0)) for x, y in top), Vector()) / 4
    for k in range(4):
        k2 = (k + 1) % 4
        pts = [Vector((top[k][0], top[k][1], ztop)), Vector((top[k2][0], top[k2][1], ztop)),
               Vector((bot[k2][0], bot[k2][1], zbot)), Vector((bot[k][0], bot[k][1], zbot))]
        c = sum(pts, Vector()) / 4
        axc = Vector((ax.x, ax.y, c.z))
        idx = [mb.vert(p) for p in pts]
        mb.face(idx, C(out_col), False, inside=axc)
        idx = [mb.vert(p) for p in pts]
        mb.face(idx, C(in_col), False, inside=c + (c - axc))


def intake():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2, z=0.12, name='concrete')
    bolts(mb, ((-1.8, -1.8), (1.8, -1.8), (-1.8, 1.8), (1.8, 1.8), (0, -1.8)), z=0.12)
    # Trichter (Referenz: gruen, Warnstreifen-Rand, senkrechte Rippen) auf Stahlgestell
    ztop, zbot = 2.2, 1.12
    hx0, hx1, hy0, hy1 = -1.55, 1.55, -1.8, 0.4
    cy = (hy0 + hy1) / 2
    top = [(hx0, hy0), (hx1, hy0), (hx1, hy1), (hx0, hy1)]
    bot = [(-0.85, cy - 0.55), (0.85, cy - 0.55), (0.85, cy + 0.55), (-0.85, cy + 0.55)]
    hopper(mb, top, bot, ztop, zbot)
    # Warnstreifen-Kragen oben
    W.hazard_bar(mb, (0, hy0, ztop + 0.06), (hx1 - hx0 + 0.14, 0.14, 0.13), 'X', n=16)
    W.hazard_bar(mb, (0, hy1, ztop + 0.06), (hx1 - hx0 + 0.14, 0.14, 0.13), 'X', n=16)
    W.hazard_bar(mb, (hx0, cy, ztop + 0.06), (0.14, hy1 - hy0 - 0.14, 0.13), 'Y', n=9)
    W.hazard_bar(mb, (hx1, cy, ztop + 0.06), (0.14, hy1 - hy0 - 0.14, 0.13), 'Y', n=9)
    # Rippen auf der Aussenhaut (folgen der Schraege) + Guertel
    for k, (tx, ty) in enumerate(top):
        bx, by = bot[k]
        W.beam(mb, (tx, ty, ztop), (bx, by, zbot), 0.12, 0.12, GREEN_D, x_hint=(0, 0, 1))
    for fx in (-0.55, 0.55):
        f = fx / 1.55
        W.beam(mb, (fx, hy0 - 0.04, ztop), (f * 0.85, cy - 0.58, zbot), 0.1, 0.08, GREEN_D, x_hint=(1, 0, 0))
        W.beam(mb, (fx, hy1 + 0.04, ztop), (f * 0.85, cy + 0.58, zbot), 0.1, 0.08, GREEN_D, x_hint=(1, 0, 0))
    for s in (-1, 1):
        W.beam(mb, (s * (hx1 + 0.04), cy, ztop), (s * 0.88, cy, zbot), 0.1, 0.08, GREEN_D, x_hint=(0, 1, 0))
    b(mb, (0, cy, zbot - 0.08), (1.86, 1.26, 0.18), GREEN_D)
    # Gestell: vier Stuetzen unter dem Trichterhals, Fussplatten, Querriegel, Diagonalen an den Seiten
    for x in (-1.25, 1.25):
        for y in (cy - 0.85, cy + 0.85):
            b(mb, (x, y, (zbot + 0.04) / 2 + 0.06), (0.16, 0.16, zbot - 0.04), GREEN)
            b(mb, (x, y, 0.15), (0.32, 0.32, 0.06), NAVY)
        W.beam(mb, (x, cy - 0.85, 0.95), (x, cy + 0.85, 0.95), 0.12, 0.14, GREEN_D, x_hint=(1, 0, 0))
        W.beam(mb, (x, cy - 0.85, 0.2), (x, cy + 0.2, 0.95), 0.1, 0.1, GREEN, x_hint=(1, 0, 0))
        W.beam(mb, (x, cy + 0.85, 0.2), (x, cy - 0.2, 0.95), 0.1, 0.1, GREEN, x_hint=(1, 0, 0))
    for y in (cy - 0.85, cy + 0.85):
        W.beam(mb, (-1.25, y, 0.95), (1.25, y, 0.95), 0.12, 0.14, GREEN_D, x_hint=(0, 1, 0))
    for x, y in ((-1.25, cy - 0.85), (1.25, cy - 0.85), (-1.25, cy + 0.85), (1.25, cy + 0.85)):
        W.cylinder(mb, (x, y - 0.09, 0.95), (x, y - 0.11, 0.95), 0.04, 6, NAVY)
    # Abzugsband unter dem Trichter nach vorn, Querband auf y = +1 (links/rechts), Stummel zum Hauptausgang
    roller_belt(mb, (0, cy - 0.3), (0, 0.55), legs=False)
    roller_belt(mb, (-1.6, 1.0), (1.6, 1.0))
    roller_belt(mb, (-1.0, 1.45), (-1.0, 1.6), legs=False)
    b(mb, (0, cy + 0.42, Z + 0.25), (0.95, 0.05, 0.4), GREEN_D)          # Abstreifer am Trichterhals
    mouth(mb, (-1.0, 2.0, Z), '+Y')
    mouth(mb, (-2.0, 1.0, Z), '-X')
    mouth(mb, (2.0, 1.0, Z), '+X')
    em = [('out_main', (-1.0, 2.0, Z)), ('out_left', (-2.0, 1.0, Z)), ('out_side', (2.0, 1.0, Z))]
    # Waage-Anzeige: gruene Saeule mit Ausleger und Display (orange Segmentziffern, beidseitig)
    px, py = 1.78, -0.6
    b(mb, (px, py, 1.25), (0.16, 0.16, 2.3), GREEN)
    b(mb, (px, py, 0.15), (0.3, 0.3, 0.06), NAVY)
    W.beam(mb, (px - 0.08, py, 1.0), (hx1 - 0.25, py, 1.0), 0.1, 0.1, GREEN_D, x_hint=(0, 1, 0))
    Md = Matrix.Translation((px - 0.02, py, 2.22)) @ Matrix.Rotation(math.pi / 2, 4, 'Z')
    bm(mb, Md, (0.62, 0.2, 0.36), GREEN)
    for s in (1, -1):
        Ms = Md @ Matrix.Rotation(0 if s > 0 else math.pi, 4, 'Z')
        bm(mb, Ms, (0.5, 0.02, 0.24), 'screen', offset=(0, 0.1, 0))
        digits(mb, Ms, 3, 0.112, h=0.15, w=0.09)
        bm(mb, Ms, (0.12, 0.02, 0.05), ORANGE, offset=(0.12, 0.1, -0.22), emit=True)
    W.lamp(mb, (px, py, 2.4))
    # Ruettelrost mit Stammen = bewegtes Teil `grate`
    gr = K.MB()
    for x in (-1.1, 0.0, 1.1):
        b(gr, (x, cy, ztop - 0.25), (0.05, hy1 - hy0 - 0.5, 0.06), 'steel', 2)
    for i, (x, dz) in enumerate(((-0.8, 0.0), (0.0, 0.08), (0.8, 0.0))):
        log(gr, (x, hy0 + 0.22, ztop - 0.02 + dz), (x + 0.05 * (i - 1), hy1 - 0.22, ztop - 0.02 + dz), 0.25, sides=8)
    piv = (0, cy, ztop)

    def work(t):
        a = 0.012 * math.sin(TAU * 12 * t)
        return {'grate': {'loc': (0, a, 0), 'rot': (0.004 * math.sin(TAU * 12 * t + 1), 0, 0)}}
    return {'name': 'intake', 'dir': DIR, 'budget': (1200, 2900),
            'bones': [('grate', piv, (piv[0], piv[1], piv[2] + 0.3), 'root')],
            'parts': [('intake_body', mb, None, 'root'), ('grate', gr, piv, 'grate')],
            'empties': em, 'actions': {'work': (work, W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ Saegewerk (2 x 2)

def blade(c, r, teeth=20, th=0.035):
    """Kreissaegeblatt (Achse X) mit Zaehnen, oranger Nabe, Flansch."""
    mb = K.MB()
    c = Vector(c)
    poly = []
    for k in range(teeth):
        a0 = TAU * k / teeth
        a1 = TAU * (k + 0.55) / teeth
        poly.append(c + Vector((0, math.cos(a0) * r * 0.86, math.sin(a0) * r * 0.86)))
        poly.append(c + Vector((0, math.cos(a1) * r, math.sin(a1) * r)))
    W.prism(mb, [p - Vector((th / 2, 0, 0)) for p in poly], (th, 0, 0), 'steel', 5)
    W.cylinder(mb, c - Vector((0.05, 0, 0)), c + Vector((0.05, 0, 0)), r * 0.2, 8, NAVY)
    W.cylinder(mb, c - Vector((0.09, 0, 0)), c + Vector((0.09, 0, 0)), r * 0.08, 6, 'steel', 2)
    return mb


def corrugated_roof(mb, x0, x1, y0, y1, z0, z1, ribs=8, col=GREEN, rib=GREEN_D, over=0.18, axis='X'):
    """Pultdach: z0 bei x0 (bzw. y0), z1 bei x1 (bzw. y1); Wellblech-Rippen quer zur Neigung."""
    if axis == 'X':
        a, c = Vector((x0 - over, (y0 + y1) / 2, z0)), Vector((x1 + over, (y0 + y1) / 2, z1))
        span = y1 - y0 + 2 * over
    else:
        a, c = Vector(((x0 + x1) / 2, y0 - over, z0)), Vector(((x0 + x1) / 2, y1 + over, z1))
        span = x1 - x0 + 2 * over
    d = c - a
    side = d.normalized().cross(Vector((0, 0, 1)))
    M = K.frame_matrix((a + c) / 2, d, side)
    bm(mb, M, (span, d.length + 0.1, 0.12), col)
    for k in range(ribs):
        o = -span / 2 + span * (k + 0.5) / ribs
        bm(mb, M, (0.07, d.length + 0.1, 0.06), rib, offset=(o, 0, 0.08))
    return M


def sawmill():
    mb = K.MB()
    W.plinth(mb, -2, 2, -2, 2, z=0.1)
    lx = -1.0
    # Rollenbahn entlang x = -1 (vorne/hinten), Luecke am Blatt
    roller_belt(mb, (lx, -1.62), (lx, -0.62), width=0.9, pitch=0.25, legs=False, trim='signal')
    roller_belt(mb, (lx, 0.62), (lx, 1.62), width=0.9, pitch=0.25, legs=False, trim='signal')
    for s in (-1, 1):
        b(mb, (lx + s * 0.49, 0, Z - 0.1), (0.08, 1.3, 0.16), GREEN_D)
    for y in (-1.45, -0.75, 0.75, 1.45):
        for s in (-1, 1):
            b(mb, (lx + s * 0.49, y, (Z - 0.2) / 2 + 0.1), (0.1, 0.1, Z - 0.2), NAVY)
        b(mb, (lx, y, 0.35), (0.98, 0.06, 0.08), NAVY)
    # Einlauf: Stamm, Auslauf: Bretter; orange Endpfosten an beiden Enden
    log(mb, (lx, -1.7, Z + 0.26), (lx, -0.66, Z + 0.26), 0.24, sides=8)
    for k in range(4):
        b(mb, (lx - 0.27 + k * 0.18, 1.12, Z + 0.06), (0.16, 1.0, 0.07), 'wood_light', 4 if k % 2 else 3)
    for k in range(3):
        b(mb, (lx - 0.18 + k * 0.18, 1.12, Z + 0.13), (0.16, 0.9, 0.07), 'wood_light', 4)
    mouth(mb, (lx, -2.0, Z), '-Y', depth=0.36)
    mouth(mb, (lx, 2.0, Z), '+Y', depth=0.36)
    # Spaene-Haufen unter dem Blatt + Spaene-Band zum Nebenausgang rechts
    W.lathe(mb, (lx, 0.0, 0.1), [(0.62, 0), (0.4, 0.22), (0.12, 0.4), (0, 0.44)], 8,
            [C('chips'), C('chips'), C('debarked')])
    roller_belt(mb, (0.1, 1.0), (1.6, 1.0), width=0.8, pitch=0.3)
    for k in range(4):
        K.add_shape(mb, K.OCTA, (0.3 + k * 0.38, 1.0 + (0.12 if k % 2 else -0.1), Z + 0.03), (0.13, 0.1, 0.05),
                    None, lambda n: C('chips'), smooth=False, rot=k)
    mouth(mb, (2.0, 1.0, Z), '+X', depth=0.36)
    em = [('in', (lx, -2.0, Z)), ('out_main', (lx, 2.0, Z)), ('out_side', (2.0, 1.0, Z))]
    # Antriebsgehaeuse (gruen) rechts neben dem Blatt, Haube ueber dem Blatt, Welle
    hx = lx - 0.6
    W.panel_box(mb, (hx, 0.0, 1.3), (0.44, 1.2, 1.2), name=GREEN, seam_name=GREEN_D, axis_faces=('+Y', '-Y'))
    b(mb, (hx, 0.0, 1.95), (0.5, 1.3, 0.1), GREEN_D)
    b(mb, (lx - 0.12, 0.0, 1.58), (0.4, 1.25, 0.26), GREEN)                 # Haube
    b(mb, (lx - 0.12, 0.0, 1.43), (0.41, 1.26, 0.04), 'signal', 4)
    W.cylinder(mb, (lx - 0.08, 0, Z - 0.05), (hx + 0.24, 0, Z - 0.05), 0.07, 6, NAVY)
    b(mb, (hx, 0.0, 0.42), (0.3, 0.9, 0.64), NAVY)
    # Schaltkasten (creme, drei Leuchten) an der Stuetze vorn
    sx, sy = -0.35, 1.72
    b(mb, (sx, sy, 1.35), (0.34, 0.14, 0.46), 'cream', 3)
    for k, col in enumerate(('green', 'roof', 'black')):
        W.cylinder(mb, (sx, sy + 0.07, 1.48 - k * 0.12), (sx, sy + 0.1, 1.48 - k * 0.12), 0.04, 6, col,
                   cap_name=col)
    W.pipe(mb, [(sx + 0.1, sy - 0.05, 1.1), (sx + 0.1, sy - 0.05, 0.75), (hx, 0.62, 0.75)], 0.025, 'black',
           sides=4)
    # Halle: vier orange Stuetzen, Navy-Rahmen + Diagonalen, gruenes Wellblech-Pultdach
    zb, zf = 3.42, 3.08
    for x in (-1.82, 1.82):
        for y, zt in ((-1.82, zb), (1.82, zf)):
            b(mb, (x, y, (zt - 0.12 + 0.1) / 2), (0.2, 0.2, zt - 0.12 - 0.1), ORANGE)
            b(mb, (x, y, 0.18), (0.3, 0.3, 0.16), NAVY)
    for x in (-1.82, 1.82):
        W.beam(mb, (x, -1.82, zb - 0.2), (x, 1.82, zf - 0.2), 0.16, 0.18, NAVY, x_hint=(1, 0, 0))
        W.beam(mb, (x, -1.72, 0.3), (x, 0.2, zb - 0.4), 0.1, 0.1, NAVY, x_hint=(1, 0, 0))
    for y, zt in ((-1.82, zb), (1.82, zf)):
        W.beam(mb, (-1.82, y, zt - 0.2), (1.82, y, zt - 0.2), 0.16, 0.18, NAVY, x_hint=(0, 1, 0))
    W.beam(mb, (-1.72, -1.82, 2.6), (1.72, -1.82, 1.3), 0.1, 0.1, NAVY, x_hint=(0, 1, 0))
    W.beam(mb, (-1.72, -1.82, 1.3), (1.72, -1.82, 2.6), 0.1, 0.1, NAVY, x_hint=(0, 1, 0))
    corrugated_roof(mb, -1.92, 1.92, -1.92, 1.92, zb - 0.04, zf - 0.04, ribs=9, axis='Y', over=0.0)
    # Schornstein + Signalsaeule auf dem Dach
    W.cylinder(mb, (1.25, -1.25, 2.9), (1.25, -1.25, 3.62), 0.13, 8, 'steel', 2)
    W.cylinder(mb, (1.25, -1.25, 3.62), (1.25, -1.25, 3.76), 0.17, 8, 'steel', 1)
    b(mb, (0.1, -0.3, 3.36), (0.16, 0.16, 0.12), 'black')
    W.cylinder(mb, (0.1, -0.3, 3.42), (0.1, -0.3, 3.5), 0.07, 8, 'green', cap_name='green')
    W.lamp(mb, (0.1, -0.3, 3.5))
    # Saegeblatt (Pivot und Achse wie vorher)
    piv = (-1.0, 0.0, Z - 0.05)
    bl = blade(piv, 0.62)
    return {'name': 'sawmill', 'dir': DIR, 'budget': (1500, 3400),
            'bones': [('saw', piv, (piv[0] + 0.3, piv[1], piv[2]), 'root')],
            'parts': [('sawmill_body', mb, None, 'root'), ('saw_blade', bl, piv, 'saw')],
            'empties': em, 'actions': {'work': (F.spin('saw', -6), W.LOOP, True), 'idle': F.IDLE},
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ Lager klein (2 x 2)

def board_wall(mb, a, c, z0, z1, normal, n, name=ORANGE, seam='orange_dark'):
    """Bretterwand-Fugen: n-1 senkrechte Leisten (Quads) knapp vor der Wand von a nach c."""
    a, c = Vector(a), Vector(c)
    nv = Vector(normal) * 0.012
    d = (c - a)
    t = d.normalized() * 0.025
    for k in range(1, n):
        p = a + d * (k / n) + nv
        quad(mb, [p - t + Vector((0, 0, z0)), p + t + Vector((0, 0, z0)), p + t + Vector((0, 0, z1)),
                  p - t + Vector((0, 0, z1))], seam, normal)


def storage_box():
    mb = K.MB()
    # Sockel (hell) mit Fuessen
    b(mb, (0, 0, 0.14), (3.8, 3.8, 0.18), 'concrete', 4)
    for x in (-1.75, 1.75):
        for y in (-1.75, 1.75):
            b(mb, (x, y, 0.03), (0.4, 0.4, 0.06), 'concrete', 2)
    z0, zw = 0.23, 1.95           # Wandfuss, Traufe
    zr = 2.68                     # First
    # Schuppen: offen nach +X; Rueckwand -X, Seitenwaende +-Y (Ports dort)
    t = 0.12
    b(mb, (-1.72, 0, (z0 + zw) / 2), (t, 3.56, zw - z0), ORANGE)
    for s in (-1, 1):
        b(mb, (0, s * 1.72, (z0 + zw) / 2), (3.56, t, zw - z0), ORANGE)
        board_wall(mb, (-1.78, s * 1.78, 0), (1.78, s * 1.78, 0), z0 + 0.02, zw - 0.02, (0, s, 0), 8)
    board_wall(mb, (-1.78, -1.78, 0), (-1.78, 1.78, 0), z0 + 0.02, zw - 0.02, (-1, 0, 0), 8)
    # Innen: dunkle Rueckseite, Eckpfosten, offene Front mit Rahmen + Kopfbaendern
    b(mb, (-1.64, 0, (z0 + zw) / 2), (0.04, 3.3, zw - z0), 'wood_dark', 2)
    for y in (-1.66, 1.66):
        b(mb, (1.7, y, (z0 + zw) / 2), (0.18, 0.18, zw - z0), ORANGE, 4)
        W.beam(mb, (1.7, y * 0.97, zw - 0.45), (1.7, y * 0.72, zw - 0.1), 0.1, 0.1, ORANGE, 2, x_hint=(1, 0, 0))
    b(mb, (1.7, 0, zw - 0.06), (0.2, 3.5, 0.14), ORANGE, 4)
    # Giebel (+X offen mit Dreieck oben, -X geschlossen)
    for x in (-1.72, 1.72):
        W.prism(mb, [(x - t / 2, -1.78, zw), (x - t / 2, 1.78, zw), (x - t / 2, 0, zr - 0.08)], (t, 0, 0), ORANGE, 3)
    # Dach: zwei Flaechen, First entlang X, Blechbahnen (Rippen) quer
    for s in (-1, 1):
        a = Vector((0, 0, zr))
        e = Vector((0, s * 1.93, zw - 0.12))
        d = e - a
        M = K.frame_matrix((a + e) / 2, d, (1, 0, 0))
        bm(mb, M, (3.94, d.length, 0.1), GREEN, offset=(0, 0, 0.05 if s > 0 else -0.05))
        for k in range(1, 6):
            bm(mb, M, (0.05, d.length * 0.98, 0.05), GREEN_D, offset=(-2.0 + 4.0 * k / 6, 0, 0.11 if s > 0 else -0.11))
    b(mb, (0, 0, zr + 0.04), (3.96, 0.2, 0.1), GREEN_D)
    # Inhalt: Brettstapel auf Palette (Schichten mit dunklen Fugen)
    px, pw, pd = 0.2, 2.2, 2.4
    for y in (-pd / 2 + 0.1, 0, pd / 2 - 0.1):
        b(mb, (px, y, z0 + 0.06), (pw, 0.12, 0.12), 'wood', 2)
    for k in range(4):
        zc = z0 + 0.2 + k * 0.2
        b(mb, (px, 0, zc), (pw, pd, 0.14), 'wood_light', 3 + (k % 2))
        if k < 3:
            for y in (-0.8, 0.0, 0.8):
                b(mb, (px + pw / 2 - 0.1, y, zc + 0.1), (0.14, 0.22, 0.06), 'wood', 3)
    # Fuellstandsanzeige (creme Rahmen, gruene Segmente) auf beiden Seitenwaenden
    for s in (-1, 1):
        b(mb, (0.9, s * 1.79, 1.1), (0.26, 0.04, 1.3), 'cream', 3)
        b(mb, (0.9, s * 1.805, 0.92), (0.16, 0.02, 0.8), 'green', 3, emit=True)
    # Ports: orange Rechteckrohre in den Seitenwaenden (Referenz: kleine Schaechte)
    mouth(mb, (-1.0, -2.0, Z), '-Y', depth=0.21)
    mouth(mb, (-1.0, 2.0, Z), '+Y', depth=0.21)
    em = [('in', (-1.0, -2.0, Z)), ('out_main', (-1.0, 2.0, Z))]
    return {'name': 'storage_box', 'dir': DIR, 'budget': (300, 1230),
            'parts': [('storage_box_body', mb, None, None)], 'empties': em,
            'footprint': (-2, 2, -2, 2), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ Verkaufsstelle (2 x 1, wie dock)
# Neu 2026-12-04 (Playtest B5: Modell nicht als Verkauf erkennbar): Marktstand-Lesart statt Laderampe.
# Annahme-Rutsche am Port auf eine Plattformwaage mit Zeigerskala, Theke unter gestreifter Markise mit
# Kasse, Muenzstapeln und Geldsack, darueber ein grosses Preisschild mit Muenze; eine Muenzsaeule zeigt
# das Symbol auch quer (Ansicht entlang Y). Symbole sind Geometrie, keine Schrift.

def letter_M(center, out):
    """Rechtshaendiger Rahmen fuer flache Symbole: lokal -y zeigt zum Betrachter (`out`), +z nach oben,
    +x nach rechts aus Sicht des Betrachters (Symbole nicht gespiegelt)."""
    y = -Vector(out).normalized()
    z = Vector((0, 0, 1))
    x = y.cross(z)
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = Vector(center)
    return M


def dollar(mb, M, s, col, d=0.03):
    """Dollarzeichen aus Quadern (Hoehe ~ s) auf der Ebene y = 0 von M, erhaben zum Betrachter."""
    w, h, t = 0.56 * s, 0.8 * s, 0.15 * s
    strokes = ((0, h / 2 - t / 2, w, t), (0, 0, w, t), (0, -h / 2 + t / 2, w, t),
               (-w / 2 + t / 2, h / 4, t, h / 2), (w / 2 - t / 2, -h / 4, t, h / 2))
    for ox, oz, sx, sz in strokes:
        bm(mb, M, (sx, d, sz), col, offset=(ox, -d / 2, oz))
    bm(mb, M, (t * 0.55, d * 1.4, h + 0.3 * s), col, offset=(0, -d * 0.7, 0))


def coin(mb, c, axis, r, th, sides=16, sym='gold_dark', both=True):
    """Muenze (Achse `axis`): dunkler Rand, helles Mittelfeld, Dollarzeichen auf einer/beiden Seiten."""
    c, n = Vector(c), Vector(axis).normalized()
    W.cylinder(mb, c - n * th / 2, c + n * th / 2, r, sides, 'gold_dark', cap_name='gold')
    for s in ((1, -1) if both else (1,)):
        f = c + n * s * th / 2
        W.cylinder(mb, f - n * s * 0.004, f + n * s * 0.014, r * 0.78, sides, 'gold', cap_name='gold_light')
        dollar(mb, letter_M(f + n * s * 0.014, n * s), r * 1.1, sym, d=0.028)


def price_tag(mb, x0, x1, z0, z1, y, th=0.08):
    """Grosses Preisschild (Spitze links, Lochoese) in der xz-Ebene bei y, beidseitig mit Muenze."""
    zc = (z0 + z1) / 2
    tip = (z1 - z0) * 0.5

    def poly(i):
        return [(x0 + i * 1.2, y, zc), (x0 + tip + i * 0.5, y, z1 - i), (x1 - i, y, z1 - i),
                (x1 - i, y, z0 + i), (x0 + tip + i * 0.5, y, z0 + i)]
    W.prism(mb, [Vector(p) - Vector((0, th / 2, 0)) for p in poly(0)], (0, th, 0), ORANGE)
    W.prism(mb, [Vector(p) - Vector((0, th / 2 + 0.012, 0)) for p in poly(0.07)], (0, th + 0.024, 0), 'cream')
    hx = x0 + tip * 0.55
    W.cylinder(mb, (hx, y - th / 2 - 0.026, zc), (hx, y + th / 2 + 0.026, zc), 0.085, 8, NAVY)
    W.cylinder(mb, (hx, y - th / 2 - 0.03, zc), (hx, y + th / 2 + 0.03, zc), 0.045, 8, 'black')
    coin(mb, ((x0 + tip + x1) / 2 + 0.04, y, zc), (0, 1, 0), (z1 - z0) * 0.41, th + 0.05)


def awning(mb, x0, x1, yb, yf, zb, zf, n=7):
    """Gestreifte Markise (gruen/creme) von hinten (yb, zb) nach vorn (yf, zf), Volant mit Zacken."""
    a, c = Vector(((x0 + x1) / 2, yb, zb)), Vector(((x0 + x1) / 2, yf, zf))
    d = c - a
    M = K.frame_matrix((a + c) / 2, d, (1, 0, 0))
    sw = (x1 - x0) / n
    for k in range(n):
        col = GREEN if k % 2 == 0 else 'cream'
        ox = -(x1 - x0) / 2 + sw * (k + 0.5)
        th = 0.06 if k % 2 == 0 else 0.07         # versetzte Dicken: keine gemeinsamen Kanten
        bm(mb, M, (sw, d.length, th), col, offset=(ox, 0, 0))
        x = x0 + sw * (k + 0.5)
        b(mb, (x, yf + 0.015, zf - 0.09), (sw, th / 2, 0.16), col)
        W.prism(mb, [(x - sw * 0.48, yf, zf - 0.17), (x + sw * 0.48, yf, zf - 0.17), (x, yf, zf - 0.29)],
                (0, 0.03, 0), col)
    b(mb, ((x0 + x1) / 2, yb - 0.02, zb), (x1 - x0 + 0.04, 0.06, 0.1), GREEN_D)


def scale_dial(mb, c, r):
    """Zeigerskala der Waage (Achse Y, beidseitig): Navy-Gehaeuse, cremefarbenes Blatt, Zeiger, Teilung."""
    c = Vector(c)
    W.cylinder(mb, c - Vector((0, 0.06, 0)), c + Vector((0, 0.06, 0)), r, 12, NAVY)
    for s in (1, -1):
        f = c + Vector((0, s * 0.06, 0))
        W.cylinder(mb, f - Vector((0, s * 0.004, 0)), f + Vector((0, s * 0.01, 0)), r * 0.84, 12, 'cream',
                   cap_name='cream')
        M = letter_M(f + Vector((0, s * 0.01, 0)), (0, s, 0))
        for k in range(5 if s > 0 else 0):
            a = math.radians(-60 + 30 * k)
            col = 'green' if k < 3 else ('signal' if k == 3 else 'stripe_red')
            Mt = M @ Matrix.Rotation(-a, 4, 'Y')
            bm(mb, Mt, (0.03, 0.012, 0.07), col, offset=(0, -0.006, r * 0.66))
        Mn = M @ Matrix.Rotation(-math.radians(35), 4, 'Y')
        bm(mb, Mn, (0.03, 0.02, r * 0.72), 'black', offset=(0, -0.02, r * 0.3))
        W.cylinder(mb, f + Vector((0, s * 0.004, 0)), f + Vector((0, s * 0.035, 0)), 0.035, 6, 'black')


def wrapped_bundle(mb, cx, cy, z, sx, sy, layers=3):
    """Foliertes Brettbuendel auf Palette (verkaufte Ware)."""
    for k in (-1, 0, 1):
        b(mb, (cx, cy + k * sy * 0.38, z + 0.05), (sx, 0.1, 0.1), 'wood', 2)
    b(mb, (cx, cy, z + 0.12), (sx + 0.04, sy + 0.04, 0.04), 'wood_light', 2)
    for k in range(layers):
        b(mb, (cx, cy, z + 0.21 + k * 0.15), (sx - 0.04, sy - 0.04, 0.13), 'wood_light', 3 + k % 2)
    top = z + 0.14 + layers * 0.15
    for dz in (0.3, top - z - 0.06):
        b(mb, (cx, cy, z + dz), (sx - 0.02, sy - 0.02, 0.04), 'stripe_white', 2)
    b(mb, (cx, cy, top + 0.005), (0.05, sy - 0.02, 0.02), 'stripe_white', 2)


def sell_point():
    mb = K.MB()
    W.plinth(mb, -2, 2, -1, 1, z=0.12)
    zf = 0.18                                          # Oberkante Holzboden im Verkaufsbereich
    # Holzboden unter dem Stand (x 0 .. 2) mit Fugen
    b(mb, (1.0, 0, 0.15), (1.96, 1.9, 0.06), 'wood', 3)
    for k in range(1, 6):
        x = 0.02 + 1.96 * k / 6
        quad(mb, [(x - 0.012, -0.95, zf + 0.002), (x + 0.012, -0.95, zf + 0.002), (x + 0.012, 0.95, zf + 0.002),
                  (x - 0.012, 0.95, zf + 0.002)], 'wood_dark', (0, 0, 1))

    # --- Annahme: offener Portalrahmen am Port, Rutsche auf die Plattformwaage
    px = -1.0
    for s in (-1, 1):
        b(mb, (px + s * 0.52, -0.95, (0.12 + Z + 0.45) / 2), (0.1, 0.1, Z + 0.45 - 0.12), ORANGE)
    b(mb, (px, -0.95, Z + 0.45), (1.14, 0.1, 0.1), ORANGE)
    b(mb, (px, -0.95, Z - 0.16), (0.94, 0.1, 0.08), 'black')
    for k in range(3):
        b(mb, (px - 0.31 + k * 0.31, -0.95, Z - 0.16), (0.155, 0.104, 0.084), 'signal', 4)
    W.cylinder(mb, (px, -0.93, Z + 0.5), (px, -0.93, Z + 0.56), 0.06, 8, 'black')
    W.lathe(mb, (px, -0.93, Z + 0.56), [(0.06, 0), (0.06, 0.09), (0, 0.13)], 8, C('lcd', emit=True))
    a3, c3 = Vector((px, -0.9, Z - 0.02)), Vector((px, -0.08, 0.66))
    d = c3 - a3
    M = K.frame_matrix((a3 + c3) / 2, d, (1, 0, 0))
    bm(mb, M, (0.86, d.length, 0.04), 'blech_dark', offset=(0, 0, -0.1))
    for k in range(5):
        p = a3.lerp(c3, (k + 0.5) / 5) - Vector((0, 0, 0.03))
        W.cylinder(mb, p - Vector((0.42, 0, 0)), p + Vector((0.42, 0, 0)), 0.05, 6, 'roller', cap=False)
    for s in (-1, 1):
        x = px + s * 0.47
        W.prism(mb, [(x - 0.03, -0.9, Z - 0.18), (x - 0.03, -0.9, Z + 0.3), (x - 0.03, -0.08, 0.92),
                     (x - 0.03, -0.08, 0.5)], (0.06, 0, 0), GREEN)
        W.beam(mb, (x, -0.9, Z + 0.32), (x, -0.08, 0.94), 0.08, 0.05, 'signal', 4, x_hint=(1, 0, 0))
        b(mb, (x, -0.5, (0.12 + 0.6) / 2), (0.08, 0.08, 0.48), NAVY)
    # Plattformwaage mit foliertem Buendel, Zeigerskala auf Saeule (Kabel zur Waage)
    b(mb, (px, 0.36, 0.33), (1.0, 0.84, 0.42), NAVY)
    b(mb, (px, 0.36, 0.565), (1.06, 0.9, 0.05), 'steel', 2)
    b(mb, (px, 0.81, 0.4), (0.7, 0.012, 0.14), 'signal', 4)
    wrapped_bundle(mb, px, 0.36, 0.59, 0.86, 0.68, layers=3)
    dx, dy = -1.72, 0.84
    b(mb, (dx, dy, (0.12 + 1.38) / 2), (0.09, 0.09, 1.26), NAVY)
    scale_dial(mb, (dx, dy, 1.62), 0.26)
    W.pipe(mb, [(px - 0.5, 0.6, 0.3), (dx, 0.6, 0.3), (dx, dy - 0.06, 0.3)], 0.02, 'black', sides=4)

    # --- Theke (Kunden vorn, +Y) mit Kasse, Muenzstapeln und Geldsack
    tx0, tx1, ty0, ty1, zt = 0.12, 1.88, 0.2, 0.74, 1.12
    tcx, tcy = (tx0 + tx1) / 2, (ty0 + ty1) / 2
    b(mb, (tcx, tcy, (zf + zt) / 2), (tx1 - tx0, ty1 - ty0, zt - zf), 'wood', 3)
    board_wall(mb, (tx0, ty1, 0), (tx1, ty1, 0), zf + 0.12, zt - 0.12, (0, 1, 0), 8, name='wood', seam='wood_dark')
    b(mb, (tcx, tcy, zf + 0.05), (tx1 - tx0 + 0.02, ty1 - ty0 + 0.02, 0.1), NAVY)
    b(mb, (tcx, tcy - 0.02, zt + 0.035), (tx1 - tx0 + 0.1, ty1 - ty0 + 0.14, 0.07), 'wood_light', 3)
    b(mb, (tcx, ty1 + 0.02, zt - 0.06), (tx1 - tx0 + 0.04, 0.04, 0.1), GREEN)
    coin(mb, (tcx, ty1 + 0.02, 0.66), (0, 1, 0), 0.24, 0.04, sides=12, both=False)
    zt2 = zt + 0.07
    # Kasse: Sockel mit offener Geldschublade (zum Personal, -Y), Tastenfeld, Doppelanzeige, gruene Lampe
    kx, ky = 1.42, 0.5
    b(mb, (kx, ky, zt2 + 0.07), (0.52, 0.44, 0.14), NAVY)
    b(mb, (kx, ky - 0.3, zt2 + 0.05), (0.46, 0.2, 0.08), NAVY_L)
    for k in range(4):
        b(mb, (kx - 0.165 + k * 0.11, ky - 0.3, zt2 + 0.095), (0.09, 0.16, 0.015), 'gold' if k % 2 else 'gold_light')
    b(mb, (kx, ky - 0.04, zt2 + 0.2), (0.48, 0.3, 0.12), GREEN)
    Mk = Matrix.Translation((kx, ky + 0.15, zt2 + 0.2)) @ Matrix.Rotation(-0.6, 4, 'X')
    bm(mb, Mk, (0.44, 0.2, 0.05), 'cream')
    for i in range(4):
        for j in range(2):
            bm(mb, Mk, (0.07, 0.06, 0.02), NAVY if i < 3 else ORANGE,
               offset=(-0.15 + i * 0.1, -0.04 + j * 0.08, 0.03))
    W.cylinder(mb, (kx + 0.12, ky - 0.08, zt2 + 0.26), (kx + 0.12, ky - 0.08, zt2 + 0.46), 0.03, 6, NAVY)
    Md = Matrix.Translation((kx + 0.12, ky - 0.08, zt2 + 0.55))
    bm(mb, Md, (0.34, 0.07, 0.2), 'screen')
    for rz in (0.0, math.pi):
        Ms = Md @ Matrix.Rotation(rz, 4, 'Z')
        bm(mb, Ms, (0.28, 0.01, 0.13), 'lcd', offset=(0, 0.037, 0), emit=True)
        for k in range(3):
            bm(mb, Ms, (0.05, 0.006, 0.08), 'plastic_dark', offset=(-0.08 + k * 0.08, 0.044, 0))
    W.cylinder(mb, (kx + 0.12, ky - 0.08, zt2 + 0.65), (kx + 0.12, ky - 0.08, zt2 + 0.69), 0.06, 6, 'black')
    W.lathe(mb, (kx + 0.12, ky - 0.08, zt2 + 0.69), [(0.05, 0), (0.05, 0.08), (0, 0.11)], 8, C('lcd', emit=True))
    # Muenzstapel
    for (x, y, n) in ((0.3, 0.56, 6), (0.46, 0.4, 9), (0.55, 0.6, 4)):
        h = 0.028 * n
        W.cylinder(mb, (x, y, zt2), (x, y, zt2 + h), 0.075, 8, 'gold', cap_name='gold_light')
    # Geldsack mit Dollarzeichen
    sx, sy = 0.86, 0.46
    W.lathe(mb, (sx, sy, zt2), [(0, 0), (0.15, 0.01), (0.2, 0.1), (0.18, 0.23), (0.09, 0.31), (0.06, 0.34),
                                (0.11, 0.4), (0.07, 0.43), (0, 0.42)], 8, C('sack', 3))
    W.cylinder(mb, (sx, sy, zt2 + 0.32), (sx, sy, zt2 + 0.36), 0.075, 8, ORANGE)
    dollar(mb, letter_M((sx, sy + 0.195, zt2 + 0.16), (0, 1, 0)), 0.2, GREEN, d=0.03)
    # Tresor hinter der Theke (Tuer nach hinten, goldenes Drehrad)
    b(mb, (1.5, -0.42, zf + 0.32), (0.5, 0.46, 0.64), NAVY)
    b(mb, (1.5, -0.655, zf + 0.32), (0.4, 0.02, 0.52), NAVY_L)
    W.cylinder(mb, (1.42, -0.665, zf + 0.36), (1.42, -0.7, zf + 0.36), 0.08, 8, 'gold', cap_name='gold_light')
    b(mb, (1.63, -0.675, zf + 0.36), (0.04, 0.04, 0.2), 'chrome')

    # --- Stand: Pfosten, Markise, grosses Preisschild
    for x in (0.12, 1.88):
        b(mb, (x, 0.9, (zf + 2.0) / 2), (0.1, 0.1, 2.0 - zf), GREEN)
        b(mb, (x, -0.86, (zf + 2.56) / 2), (0.12, 0.12, 2.56 - zf), GREEN)
        b(mb, (x, -0.86, zf + 0.04), (0.2, 0.2, 0.08), NAVY_L)
        b(mb, (x, 0.9, zf + 0.04), (0.18, 0.18, 0.08), NAVY_L)
        W.beam(mb, (x, -0.86, 1.7), (x, -0.3, 2.28), 0.07, 0.07, GREEN_D, x_hint=(1, 0, 0))
    awning(mb, 0.04, 1.96, -0.94, 0.96, 2.38, 2.0)
    price_tag(mb, -0.2, 1.97, 2.56, 3.5, -0.86)

    # --- Muenzsaeule links hinten (Symbol quer zur Hauptansicht lesbar)
    cx, cy = -1.82, -0.42
    b(mb, (cx, cy, (0.12 + 2.3) / 2), (0.13, 0.13, 2.3 - 0.12), GREEN)
    b(mb, (cx, cy, 0.16), (0.26, 0.26, 0.08), NAVY_L)
    b(mb, (cx, cy, 2.33), (0.16, 0.3, 0.08), ORANGE)
    coin(mb, (cx, cy, 2.86), (1, 0, 0), 0.46, 0.1)

    return {'name': 'sell_point', 'dir': DIR, 'budget': (1200, 3200),
            'parts': [('sell_point_body', mb, None, None)],
            'empties': [('in', (-1.0, -1.0, Z))],
            'footprint': (-2, 2, -1, 1), 'view': {'human': (2.6, 0)}}


# ------------------------------------------------------------------ Fern-Varianten (<= 150 Dreiecke)

F2 = (-2, 2, -2, 2)
P2 = ('box', (0, 0, 0.06), (3.9, 3.9, 0.12), 'concrete')
FAR = [
    F._far('intake', F2, [P2, ('cone', (0, -0.65, 1.12), (0, -0.65, 2.2), 0.95, 1.85, 4, GREEN),
                          ('box', (0, -0.7, 2.16), (2.5, 1.8, 0.16), 'wood'),
                          ('box', (0, -0.7, 0.6), (2.6, 1.7, 1.0), GREEN_D),
                          ('box', (0, 1.0, 0.72), (3.6, 1.0, 0.14), NAVY),
                          ('box', (-1.0, 1.75, 0.8), (1.0, 0.5, 0.8), ORANGE),
                          ('box', (1.78, -0.6, 1.25), (0.16, 0.16, 2.3), GREEN)]),
    F._far('sawmill', F2, [P2, ('box', (0, 0, 3.25), (3.9, 3.9, 0.16), GREEN),
                           ('box', (-1.82, -1.82, 1.6), (0.2, 0.2, 3.2), ORANGE),
                           ('box', (1.82, -1.82, 1.6), (0.2, 0.2, 3.2), ORANGE),
                           ('box', (-1.82, 1.82, 1.55), (0.2, 0.2, 3.1), ORANGE),
                           ('box', (1.82, 1.82, 1.55), (0.2, 0.2, 3.1), ORANGE),
                           ('box', (-1.0, 0, 0.7), (1.0, 3.6, 0.16), NAVY),
                           ('box', (-1.0, 0, 0.9), (0.05, 1.2, 1.1), 'steel', 5),
                           ('box', (-1.6, 0, 1.3), (0.44, 1.2, 1.2), GREEN),
                           ('cyl', (1.25, -1.25, 3.2), (1.25, -1.25, 3.76), 0.15, 6, 'steel')]),
    F._far('storage_box', F2, [P2, ('box', (-0.15, 0, 1.09), (3.3, 3.56, 1.72), ORANGE),
                               ('box', (1.7, 0, 1.09), (0.2, 3.56, 1.72), 'wood_dark'),
                               ('cone', (0, 0, 1.9), (0, 0, 2.7), 2.75, 0.15, 4, GREEN),
                               ('box', (-1.0, 0, 0.8), (1.1, 4.0, 0.9), ORANGE)]),
    F._far('sell_point', (-2, 2, -1, 1), [('box', (0, 0, 0.08), (3.9, 1.9, 0.16), 'concrete'),
                                          ('box', (1.0, 0.47, 0.65), (1.76, 0.54, 0.94), 'wood'),
                                          ('box', (1.0, 0.0, 2.2), (1.92, 1.9, 0.1), GREEN),
                                          ('box', (1.0, -0.86, 1.3), (1.8, 0.12, 2.3), GREEN_D),
                                          ('box', (0.88, -0.86, 3.03), (2.17, 0.08, 0.94), ORANGE),
                                          ('cyl', (1.07, -0.95, 3.03), (1.07, -0.77, 3.03), 0.38, 6, 'gold'),
                                          ('box', (-1.0, 0.36, 0.55), (1.0, 0.84, 0.7), NAVY),
                                          ('box', (-1.0, 0.36, 1.05), (0.82, 0.64, 0.4), 'wood_light'),
                                          ('box', (-1.82, -0.42, 1.2), (0.13, 0.13, 2.2), GREEN),
                                          ('cyl', (-1.88, -0.42, 2.86), (-1.76, -0.42, 2.86), 0.46, 6, 'gold')]),
]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([intake, sawmill, storage_box, sell_point] + FAR, DIR, 'chain_l', cols=4, argv=_args)
    print('DONE')
