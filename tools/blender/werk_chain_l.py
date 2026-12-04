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
  sell_point:  neu (Grundflaeche wie dock: 2 x 1 Felder), sell_point_body, Empty in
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

def rail(mb, a, c, h=1.0, name=NAVY, posts=True):
    a, c = Vector(a), Vector(c)
    if posts:
        n = max(2, int((c - a).length / 1.2) + 1)
        for k in range(n):
            p = a.lerp(c, k / (n - 1))
            b(mb, (p.x, p.y, p.z + h / 2), (0.07, 0.07, h), name)
    W.beam(mb, a + Vector((0, 0, h)), c + Vector((0, 0, h)), 0.07, 0.07, name, 4, x_hint=(0, 0, 1))
    W.beam(mb, a + Vector((0, 0, h * 0.5)), c + Vector((0, 0, h * 0.5)), 0.05, 0.05, name, 3, x_hint=(0, 0, 1))


def sell_point():
    mb = K.MB()
    zd = 0.75                                  # Oberkante Deck (Band laeuft auf Bandhoehe ueber das Deck)
    x0, x1, y0, y1 = -1.98, 0.95, -0.98, 0.98  # Deck; Treppe x 0.95 .. 2.0
    # Stahlbuehne: Navy-Rahmen, Beine mit Fussplatten, Diagonalen
    for s in (-1, 1):
        b(mb, ((x0 + x1) / 2, s * (y1 - 0.06), zd - 0.16), (x1 - x0, 0.12, 0.22), NAVY)
    b(mb, (x0 + 0.06, 0, zd - 0.16), (0.12, y1 - y0, 0.22), NAVY)
    b(mb, (x1 - 0.06, 0, zd - 0.16), (0.12, y1 - y0, 0.22), NAVY)
    for x in (x0 + 0.1, -0.45, x1 - 0.1):
        for y in (y0 + 0.1, y1 - 0.1):
            b(mb, (x, y, (zd - 0.27) / 2), (0.16, 0.16, zd - 0.27), NAVY)
            b(mb, (x, y, 0.03), (0.22, 0.22, 0.06), NAVY_L)
    for s in (-1, 1):
        y = s * (y1 - 0.1)
        W.beam(mb, (x0 + 0.15, y, 0.2), (-0.55, y, zd - 0.3), 0.08, 0.08, NAVY, x_hint=(0, 1, 0))
        W.beam(mb, (x1 - 0.15, y, 0.2), (-0.35, y, zd - 0.3), 0.08, 0.08, NAVY, x_hint=(0, 1, 0))
    # Holzdeck (Bretter), Luecke fuer das Band bei x = -1
    for (a, c) in ((x0, -1.52), (-0.48, x1)):
        b(mb, ((a + c) / 2, 0, zd - 0.03), (c - a, y1 - y0, 0.06), 'wood', 3)
        n = int((c - a) / 0.3)
        for k in range(1, n):
            xx = a + (c - a) * k / n
            quad(mb, [(xx - 0.012, y0, zd + 0.002), (xx + 0.012, y0, zd + 0.002), (xx + 0.012, y1, zd + 0.002),
                      (xx - 0.012, y1, zd + 0.002)], 'wood_dark', (0, 0, 1))
    # Foerderband vom Eingang (hinten, Bandhoehe) schraeg hoch nach vorn (gruen mit gelber Kante)
    a3, c3 = Vector((-1.0, -0.62, Z)), Vector((-1.0, 0.88, Z + 0.1))
    d = c3 - a3
    M = K.frame_matrix((a3 + c3) / 2, d, (1, 0, 0))
    bm(mb, M, (0.86, d.length, 0.04), 'belt_rubber', offset=(0, 0, -0.03))
    for s in (-1, 1):
        bm(mb, M, (0.08, d.length, 0.24), GREEN, offset=(s * 0.47, 0, -0.06))
        bm(mb, M, (0.09, d.length * 0.99, 0.04), 'signal', offset=(s * 0.47, 0, 0.08), base=4)
    for k in range(7):
        p = a3.lerp(c3, (k + 0.5) / 7) - Vector((0, 0, 0.01))
        W.cylinder(mb, p - Vector((0.42, 0, 0)), p + Vector((0.42, 0, 0)), 0.05, 6, 'roller', cap=False)
    mouth(mb, (-1.0, -1.0, Z), '-Y', depth=0.38)
    # Kassenterminal (gruen, creme Front mit Muenze, Bildschirm, gruene Lampe)
    kx, ky = -1.68, 0.25
    b(mb, (kx, ky, zd + 0.75), (0.5, 0.5, 1.5), GREEN)
    b(mb, (kx, ky + 0.02, zd + 1.52), (0.54, 0.56, 0.06), GREEN_D)
    Mk = Matrix.Translation((kx, ky + 0.26, zd + 0.6))
    bm(mb, Mk, (0.32, 0.02, 0.62), 'cream', offset=(0, 0, 0))
    W.lathe(mb, W.axis_M((kx, ky + 0.272, zd + 0.52), (0, 1, 0)), [(0, 0.012), (0.11, 0.012), (0.11, 0)], 8,
            [C('signal', 4), C('ochre')])
    b(mb, (kx, ky + 0.285, zd + 0.52), (0.03, 0.006, 0.12), 'black')
    Ms = Matrix.Translation((kx, ky + 0.27, zd + 1.2)) @ Matrix.Rotation(-0.3, 4, 'X')
    bm(mb, Ms, (0.32, 0.04, 0.22), 'screen', offset=(0, 0, 0))
    bm(mb, Ms, (0.26, 0.01, 0.15), 'glass_dark', offset=(0, 0.02, 0), emit=True)
    b(mb, (kx, ky, zd + 1.58), (0.16, 0.16, 0.08), 'black')
    W.cylinder(mb, (kx, ky, zd + 1.62), (kx, ky, zd + 1.78), 0.08, 6, 'lcd', cap_name='lcd')
    # Palette mit foliertem Brettstapel (Spanngurte)
    px, py = 0.15, -0.15
    for k in (-1, 0, 1):
        b(mb, (px, py + k * 0.42, zd + 0.06), (1.2, 0.12, 0.12), 'wood', 2)
    b(mb, (px, py, zd + 0.14), (1.24, 1.08, 0.05), 'wood_light', 2)
    for k in range(4):
        b(mb, (px, py, zd + 0.24 + k * 0.17), (1.16, 1.0, 0.15), 'wood_light', 3 + k % 2)
    for dz in (0.4, 0.66):
        b(mb, (px, py, zd + dz), (1.18, 1.02, 0.05), 'stripe_white', 2)
    for dx in (-0.35, 0.35):
        b(mb, (px + dx, py, zd + 0.835), (0.05, 1.02, 0.02), 'stripe_white', 2)
    # Gelaender: hinten, links, vorne rechts
    rail(mb, (x0 + 0.05, y0 + 0.05, zd), (x1, y0 + 0.05, zd))
    rail(mb, (x0 + 0.05, y0 + 0.05, zd), (x0 + 0.05, y1 - 0.05, zd))
    rail(mb, (-0.4, y1 - 0.05, zd), (x1, y1 - 0.05, zd))
    # Treppe (rechts, nach +X absteigend), Stufen mit gelber Kante
    nst = 3
    run = (2.0 - x1) / nst
    rise = zd / (nst + 0.0)
    for k in range(nst):
        x = x1 + run * (k + 0.5)
        z = zd - rise * (k + 1)
        b(mb, (x, 0.15, z), (run, 1.1, 0.06), NAVY_L)
        b(mb, (x - run / 2 + 0.04, 0.15, z + 0.035), (0.06, 1.1, 0.012), 'signal', 4)
    for y in (-0.42, 0.72):
        W.beam(mb, (x1, y, zd - 0.05), (1.86, y, 0.12), 0.08, 0.18, NAVY, x_hint=(0, 1, 0))
        W.beam(mb, (x1, y, zd + 0.95), (1.93, y, 0.95), 0.06, 0.06, NAVY, 4, x_hint=(0, 0, 1))
        b(mb, (1.93, y, 0.47), (0.07, 0.07, 0.94), NAVY)
    # Banner zwischen zwei gruenen Pfosten (ohne Schrift; Textur/Label kann das Spiel setzen)
    for x in (x0 + 0.08, x1 - 0.08):
        b(mb, (x, y0 + 0.08, zd + 1.0), (0.12, 0.12, 2.0), GREEN)
        b(mb, (x, y0 + 0.08, zd + 2.04), (0.16, 0.16, 0.08), ORANGE)
    bw = (x1 - 0.2) - (x0 + 0.2)
    bx = (x0 + x1) / 2
    b(mb, (bx, y0 + 0.08, zd + 1.72), (bw, 0.03, 0.46), 'cream', 3)
    for z in (zd + 1.97, zd + 1.47):
        b(mb, (bx, y0 + 0.08, z), (bw + 0.02, 0.05, 0.05), ORANGE)
    return {'name': 'sell_point', 'dir': DIR, 'budget': (800, 2400),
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
    F._far('sell_point', (-2, 2, -1, 1), [('box', (-0.5, 0, 0.55), (2.9, 1.9, 1.0), NAVY),
                                          ('box', (-0.5, 0, 1.03), (2.9, 1.9, 0.06), 'wood'),
                                          ('box', (1.45, 0.15, 0.5), (1.0, 1.1, 0.9), NAVY_L),
                                          ('box', (-1.72, 0.25, 1.73), (0.42, 0.5, 1.36), GREEN),
                                          ('box', (0.15, -0.15, 1.55), (1.2, 1.1, 0.9), 'wood_light'),
                                          ('box', (-0.5, -0.9, 2.77), (2.7, 0.05, 0.5), 'cream'),
                                          ('box', (-1.9, -0.9, 2.05), (0.12, 0.12, 2.0), GREEN),
                                          ('box', (0.87, -0.9, 2.05), (0.12, 0.12, 2.0), GREEN)]),
]


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    W.run_all([intake, sawmill, storage_box, sell_point] + FAR, DIR, 'chain_l', cols=4, argv=_args)
    print('DONE')
