"""KAHLSCHLAG – Paket B: Gueter und Los-Modelle fuer die Foerderbaender (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_goods.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/goods/<id>.glb, manifest.json, Einzelvorschauen docs/art/werk/goods/<id>.png
und den Bogen docs/art/preview_werk_goods.png.

Gueter: Breite (X) <= 1,2 m, Hoehe <= 0,9 m, Ursprung unten mittig, Laengsachse = Laufrichtung (Y),
Budget <= 400 Dreiecke. good_securities: Siegel als eigenes Objekt "seal" (Farbe je Druckvorlage).
Los-Raenge lot_rank1..5: gleicher Ursprung, auf ein Band-Feld (2 x 2 m) zentriert. Rang 4/5 (Container)
haengen absichtlich ueber das Feld hinaus; Seriennummer-Optik nur aus Ziffern und Strichcode.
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
K, KK, C, box = W.K, W.KK, W.C, W.box
DIR = 'goods'
GOOD_FP = (-0.6, 0.6, -1.0, 1.0)
CELL_FP = (-1.0, 1.0, -1.0, 1.0)
MAX_H = 0.9


# ------------------------------------------------------------------ Helfer

def log(mb, x, y0, z, length, r, sides=8, bark='bark', bark2='bark_light', end='debarked_end', core='wood_light',
        axis=(0, 1, 0), simple=False):
    """Liegender Stamm entlang axis ab Punkt (x, y0, z) (Achsmitte), Hirnholz mit Kern.
    simple=True: ohne Kernring (spart Dreiecke bei Stapeln)."""
    M = W.axis_M((x, y0, z), axis)
    L = length
    if simple:
        prof = [(0, 0), (r * 0.86, 0), (r, 0.03), (r, L - 0.03), (r * 0.86, L), (0, L)]
        cells = [C(end), C(bark2), C(bark), C(bark2), C(end)]
        W.lathe(mb, M, prof, sides, cells, phase=math.pi / sides)
        return
    prof = [(0, 0), (r * 0.35, 0), (r * 0.86, 0), (r, 0.03), (r, L - 0.03), (r * 0.86, L), (r * 0.35, L), (0, L)]
    cells = [C(core, 3), C(end), C(bark2), C(bark), C(bark2), C(end), C(core, 3)]
    W.lathe(mb, M, prof, sides, cells, phase=math.pi / sides)


def top_M(x, y, z):
    """Matrix fuer Schrift/Piktogramme auf einer Oberseite (lesbar von vorne, Oberkante zeigt nach -Y)."""
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2, 4, 'X')


def heap(mb, cx, cy, R, H, rings, sides, colors, rng, z0=0.0, jitter=0.12, squash=1.0):
    """Unregelmaessiger Haufen (Kuppel ohne Boden). colors: Liste von Zellnamen (zufaellig je Flaeche)."""
    ring_v = []
    for i in range(rings):
        t = i / rings
        rr = R * (1 - t) * (1 + (rng.uniform(-jitter, jitter) if i > 0 else 0))
        zz = z0 + H * math.sin(t * math.pi / 2) ** 0.8
        ring = []
        for k in range(sides):
            a = 2 * math.pi * (k + 0.5 * (i % 2)) / sides
            j = 1 + rng.uniform(-jitter, jitter)
            ring.append(mb.vert((cx + math.cos(a) * rr * j, cy + math.sin(a) * rr * j * squash,
                                 zz + (rng.uniform(-jitter, jitter) * H * 0.3 if i > 0 else 0))))
        ring_v.append(ring)
    top = mb.vert((cx + rng.uniform(-0.05, 0.05) * R, cy, z0 + H))
    inside = Vector((cx, cy, z0 - 0.01))
    for i in range(rings - 1):
        a, b = ring_v[i], ring_v[i + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face([a[k], a[k2], b[k2], b[k]], C(rng.choice(colors)), False, inside=inside)
    for k in range(sides):
        mb.face([ring_v[-1][k], ring_v[-1][(k + 1) % sides], top], C(rng.choice(colors)), False, inside=inside)


def flat_rect(mb, M, u0, v0, u1, v1, name, base=3, lift=0.002):
    """Flaches Rechteck (Piktogramm) in der Text-Ebene von M: u nach rechts (lesend), v nach oben."""
    q = [mb.vert(M @ Vector((-u, lift, v))) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
    n_out = (M.to_3x3() @ Vector((0, 1, 0))).normalized()
    c = sum((mb.v[i] for i in q), Vector()) / 4
    cell = C(name, base) if KK.PAL.has_family(name) else C(name)
    mb.face(q, cell, False, inside=c - n_out)


def carton(mb, sx, sy, sz, icon=None, banderole=False, sticker=None):
    """Flachpaket-Karton mit Klebeband, Aufdruck FLACHPACK oben und vorne, optional Piktogramm."""
    box(mb, (0, 0, sz / 2), (sx, sy, sz), 'cardboard', bevel=0)
    # Klebeband laengs ueber den Deckel
    box(mb, (0, 0, sz + 0.002), (0.06, sy + 0.004, 0.004), 'cream', 3, bevel=0)
    M = top_M(0, 0, sz + 0.004)
    h = min(0.085, sx * 0.85 / 7.6)
    if not sticker:
        W.text(mb, 'FLACHPACK', None, h, C('navy', 2), M=Matrix.Translation((0, -sy * 0.25, 0)) @ M)
    W.text(mb, 'FLACHPACK', (0, sy / 2 + 0.001, sz * 0.5 - h * 0.5), min(h, sz * 0.5), C('navy', 2), facing='+Y')
    if icon:
        Mi = Matrix.Translation((0, sy * 0.18, 0)) @ M
        s = min(sx, sy) * 0.32
        for u0, v0, u1, v1 in ICONS[icon]:
            flat_rect(mb, Mi, u0 * s, v0 * s, u1 * s, v1 * s, 'navy', 2)
    if banderole:
        # glaenzende Beiz-Banderole quer um den Karton
        for yy in (-sy * 0.05,):
            box(mb, (0, yy, (sz + 0.006) / 2), (sx + 0.012, 0.16, sz + 0.006), 'lacquer_shine', bevel=0)
            box(mb, (0, yy, (sz + 0.008) / 2), (sx + 0.014, 0.03, sz + 0.008), 'lacquer', bevel=0)
    if sticker:
        sw = W.text_width(sticker, 0.06) + 0.06
        box(mb, (0, -sy * 0.3, sz + 0.004), (sw, 0.11, 0.006), 'gold', bevel=0)
        W.text(mb, sticker, None, 0.06, C('navy', 1), M=Matrix.Translation((0, -sy * 0.3 + 0.03, 0.008)) @
               top_M(0, 0, sz + 0.0))


# Piktogramme in Einheiten (-1..1), v nach oben
ICONS = {
    'chair': [(-0.5, -1, -0.38, 0.0), (0.38, -1, 0.5, 0.0), (-0.5, 0.0, 0.5, 0.14), (0.38, 0.14, 0.5, 1.0)],
    'table': [(-1, 0.25, 1, 0.42), (-0.85, -0.8, -0.7, 0.25), (0.7, -0.8, 0.85, 0.25)],
    'cabinet': [(-0.6, -1, 0.6, -0.86), (-0.6, 0.86, 0.6, 1), (-0.6, -0.86, -0.46, 0.86),
                (0.46, -0.86, 0.6, 0.86), (-0.07, -0.86, 0.07, 0.86)],
}


def spec(name, parts, budget=400, fp=GOOD_FP, view=None, empties=None):
    s = {'name': name, 'dir': DIR, 'budget': (0, budget), 'parts': parts, 'footprint': fp}
    if view:
        s['view'] = view
    if empties:
        s['empties'] = empties
    return s


# ------------------------------------------------------------------ Gueter

def good_log():
    mb = K.MB()
    r = 0.21
    log(mb, 0, -0.8, r * math.cos(math.pi / 8), 1.6, r)
    # Aststummel und Rindenwulst
    W.cylinder(mb, (0.12, 0.2, r + 0.12), (0.2, 0.28, r + 0.26), 0.04, 5, 'bark', cap_name='debarked_end')
    W.cylinder(mb, (-0.17, -0.35, r + 0.06), (-0.3, -0.38, r + 0.16), 0.035, 5, 'bark', cap_name='debarked_end')
    box(mb, (0.0, 0.45, 2 * r - 0.005), (0.12, 0.16, 0.03), 'bark_light', bevel=0.3)
    return spec('good_log', [('good_log', mb)])


def good_debarked():
    mb = K.MB()
    r = 0.19
    log(mb, 0, -0.8, r, 1.6, r, sides=10, bark='debarked', bark2='debarked_end', end='debarked_end',
        core='wood_light')
    # Schaelspuren (Restrinde in Streifen)
    for y, a in ((-0.4, 0.4), (0.15, 2.0), (0.5, 2.7)):
        x, z = math.cos(a) * r, r + math.sin(a) * r
        Mr = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a - math.pi / 2, 4, 'Y')
        KK.box_m(mb, Mr, (0.06, 0.22, 0.012), 'bark', bevel=0)
    return spec('good_debarked', [('good_debarked', mb)])


def good_bark():
    mb = K.MB()
    rng = random.Random(11)
    heap(mb, 0, 0, 0.55, 0.32, 3, 9, ['bark', 'bark', 'bark_light', 'wood_dark'], rng, squash=1.35)
    for i in range(9):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.15, 0.45)
        x, y = math.cos(a) * d * 0.85, math.sin(a) * d * 1.3
        z = 0.32 * (1 - (d / 0.6) ** 2) + 0.02
        M = (Matrix.Translation((x, y, max(0.03, z))) @ Matrix.Rotation(rng.uniform(0, 3.1), 4, 'Z') @
             Matrix.Rotation(rng.uniform(-0.5, 0.5), 4, 'X') @ Matrix.Rotation(rng.uniform(-0.4, 0.4), 4, 'Y'))
        KK.box_m(mb, M, (rng.uniform(0.08, 0.14), rng.uniform(0.3, 0.5), 0.03),
                 rng.choice(['bark', 'bark_light']), bevel=0)
    return spec('good_bark', [('good_bark', mb)])


def good_planks():
    mb = K.MB()
    nx, nz, pw, ph, L = 5, 4, 0.19, 0.05, 1.6
    z0 = 0.06
    # Stapelhoelzer unten
    for y in (-0.55, 0.55):
        box(mb, (0, y, z0 / 2), (nx * pw + 0.1, 0.08, z0), 'wood_dark', bevel=0)
    for i in range(nx):
        for j in range(nz):
            x = -nx * pw / 2 + pw * (i + 0.5)
            z = z0 + ph * (j + 0.5)
            dy = ((i * 7 + j * 3) % 5 - 2) * 0.012
            box(mb, (x, dy, z), (pw - 0.008, L, ph - 0.004), 'wood_light' if (i + j) % 3 else 'wood', 4 if (i + j) % 2 else 3,
                bevel=0)
    # Spanngurte (orange) mit Ratsche
    top = z0 + nz * ph
    w = nx * pw
    for y in (-0.45, 0.45):
        box(mb, (0, y, top + 0.004), (w + 0.02, 0.05, 0.008), 'orange', bevel=0)
        box(mb, (0, y, z0 - 0.004), (w + 0.02, 0.05, 0.008), 'orange', bevel=0)
        for s in (-1, 1):
            box(mb, (s * (w / 2 + 0.006), y, (top + z0) / 2), (0.008, 0.05, top - z0 + 0.016), 'orange', bevel=0)
    box(mb, (0.2, 0.45, top + 0.025), (0.08, 0.1, 0.035), 'steel', 4, bevel=0)
    return spec('good_planks', [('good_planks', mb)])


def good_chips():
    mb = K.MB()
    rng = random.Random(5)
    heap(mb, 0, 0, 0.55, 0.38, 4, 10, ['chips', 'chips', 'debarked', 'wood_light'], rng, squash=1.4, jitter=0.08)
    for i in range(14):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0.1, 0.5)
        x, y = math.cos(a) * d * 0.9, math.sin(a) * d * 1.3
        z = 0.38 * max(0.0, 1 - (d / 0.58) ** 1.6) + 0.01
        M = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(rng.uniform(0, 3.1), 4, 'Z') @
             Matrix.Rotation(rng.uniform(-0.6, 0.6), 4, 'X'))
        KK.box_m(mb, M, (0.05, 0.09, 0.012), rng.choice(['chips', 'debarked_end', 'wood_light']), bevel=0)
    return spec('good_chips', [('good_chips', mb)])


def good_furniture(kind, size):
    mb = K.MB()
    carton(mb, *size, icon=kind)
    return spec('good_furniture_' + kind, [('good_furniture_' + kind, mb)])


def good_fine_furniture():
    mb = K.MB()
    carton(mb, 0.6, 1.0, 0.16, icon='chair', banderole=True, sticker='EDELHOLZ')
    return spec('good_fine_furniture', [('good_fine_furniture', mb)])


def good_pellets():
    mb = K.MB()
    sx, sy, sz = 0.5, 0.8, 0.24
    box(mb, (0, 0, sz / 2), (sx, sy, sz), 'sack', bevel=0.55)
    # Naehte / zugenaehte Enden
    for s in (-1, 1):
        box(mb, (0, s * (sy / 2 + 0.01), sz * 0.5), (sx * 0.9, 0.04, sz * 0.35), 'sack', bevel=0.3)
        box(mb, (0, s * (sy / 2 + 0.032), sz * 0.5), (sx * 0.86, 0.006, 0.02), 'cardboard_dark', bevel=0)
    # Gruener Aufdruck-Streifen + BIO + Blatt
    box(mb, (0, -0.22, sz + 0.002), (sx * 0.8, 0.06, 0.004), 'plastic_dark', bevel=0)
    W.text(mb, 'BIO', None, 0.13, C('plastic_dark'), M=Matrix.Translation((0, 0.06, 0)) @ top_M(0, 0, sz + 0.003))
    Mleaf = Matrix.Translation((0.0, 0.26, sz + 0.003)) @ Matrix.Rotation(0.6, 4, 'Z')
    KK.box_m(mb, Mleaf, (0.06, 0.12, 0.004), 'plastic_green', bevel=0)
    W.text(mb, 'BIO', (0, sy / 2 + 0.036, sz * 0.42), 0.07, C('plastic_dark'), facing='+Y')
    # Pellets, die aus dem Sack rieseln (Duesenloch)
    for i, (x, y) in enumerate(((0.18, 0.43), (0.22, 0.47), (0.15, 0.49))):
        W.cylinder(mb, (x, y, 0.005), (x, y, 0.03), 0.012, 4, 'pellet')
    return spec('good_pellets', [('good_pellets', mb)])


def good_paper():
    mb = K.MB()
    R, r0, L = 0.42, 0.07, 1.0
    M = W.axis_M((-L / 2, 0, R + 0.006), (1, 0, 0))
    prof = [(r0, 0), (R - 0.02, 0), (R, 0.02), (R, L - 0.02), (R - 0.02, L), (r0, L), (r0, 0)]
    W.lathe(mb, M, prof, 14, [C('paper'), C('steam'), C('paper'), C('steam'), C('paper'), C('cardboard_dark')],
            phase=math.pi / 14)
    # Huelle-Banderolen
    for x in (-0.3, 0.3):
        W.cylinder(mb, (x - 0.03, 0, R + 0.006), (x + 0.03, 0, R + 0.006), R + 0.006, 14, 'cardboard', cap=False)
    # Unterlegkeile
    for x in (-0.38, 0.38):
        for s in (-1, 1):
            W.prism(mb, [(x - 0.05, s * 0.18, 0), (x - 0.05, s * 0.4, 0), (x - 0.05, s * 0.4, 0.1)], (0.1, 0, 0),
                    'wood', 3)
    return spec('good_paper', [('good_paper', mb)])


def good_securities():
    mb = K.MB()
    sx, sy = 0.5, 0.7
    z = 0.0
    rng = random.Random(3)
    for i in range(5):
        h = 0.035
        dx, dy = rng.uniform(-0.015, 0.015), rng.uniform(-0.015, 0.015)
        box(mb, (dx, dy, z + h / 2), (sx, sy, h), 'doc' if i % 2 else 'paper', bevel=0)
        # Zierrand der obersten Urkunde
        z += h
    top = z
    for u0, v0, u1, v1 in ((-0.22, 0.30, 0.22, 0.32), (-0.22, -0.32, 0.22, -0.30), (-0.22, -0.32, -0.2, 0.32),
                           (0.2, -0.32, 0.22, 0.32)):
        flat_rect(mb, top_M(0, 0, top), u0, v0, u1, v1, 'label_gold')
    # Zeilen (Text-Optik ohne Text)
    for k in range(5):
        v = 0.2 - k * 0.07
        flat_rect(mb, top_M(0, 0, top), -0.16, v, 0.16 - (k % 2) * 0.06, v + 0.012, 'steel', 2)
    # Kordel kreuzweise
    box(mb, (0, 0, top / 2), (sx + 0.01, 0.025, top + 0.008), 'ribbon', bevel=0)
    box(mb, (0, 0, top / 2), (0.025, sy + 0.01, top + 0.008), 'ribbon', bevel=0)
    # zwei gerollte Urkunden obenauf
    for x, y in ((-0.12, -0.12), (0.1, -0.2)):
        W.cylinder(mb, (x - 0.16, y, top + 0.035), (x + 0.16, y, top + 0.035), 0.035, 6, 'doc', cap_name='paper')
        W.cylinder(mb, (x - 0.02, y, top + 0.035), (x + 0.02, y, top + 0.035), 0.038, 6, 'ribbon', cap=False)
    seal = K.MB()
    sz0 = top + 0.004
    prof = [(0, 0), (0.07, 0), (0.075, 0.012), (0.06, 0.022), (0.035, 0.026), (0, 0.026)]
    W.lathe(seal, (0, 0.05, sz0), prof, 12, [C('seal_red'), C('seal_red'), C('seal_red'), C('ribbon'), C('ribbon')])
    # Siegelbaender
    for s in (-1, 1):
        Mb = Matrix.Translation((s * 0.03, 0.12, top + 0.002)) @ Matrix.Rotation(s * 0.3, 4, 'Z')
        KK.box_m(seal, Mb, (0.03, 0.1, 0.003), 'seal_red', bevel=0)
    return spec('good_securities', [('good_securities', mb), ('seal', seal, (0, 0.05, sz0))])


# ------------------------------------------------------------------ Lose

def lot_rank1():
    mb = K.MB()
    r = 0.3
    log(mb, 0, -0.9, r, 1.8, r, sides=10)
    W.cylinder(mb, (0.2, 0.3, r + 0.2), (0.32, 0.36, r + 0.36), 0.05, 5, 'bark', cap_name='debarked_end')
    box(mb, (0, 0.45, 0.04), (0.5, 0.1, 0.08), 'wood_dark', bevel=0)
    box(mb, (0, -0.45, 0.04), (0.5, 0.1, 0.08), 'wood_dark', bevel=0)
    return spec('lot_rank1', [('lot_rank1', mb)], fp=CELL_FP, view={'width': 3.6})


def lot_rank2():
    mb = K.MB()
    r = 0.19
    z0 = 0.03
    cs = [(-2 * r, z0 + r), (0, z0 + r), (2 * r, z0 + r), (-r, z0 + r + r * 1.732), (r, z0 + r + r * 1.732),
          (0, z0 + r + 2 * r * 1.732)]
    for i, (x, z) in enumerate(cs):
        L = 1.7 + (i % 3 - 1) * 0.08
        log(mb, x, -L / 2, z, L, r, sides=7, simple=True)
    # Kette um das Buendel (zwei Schlaufen) mit Haken
    hull = [(-3 * r - 0.015, z0 + r), (-2 * r, z0 - 0.015), (2 * r, z0 - 0.015), (3 * r + 0.015, z0 + r),
            (r * 1.0 + 0.2, cs[4][1] + 0.12), (0, cs[5][1] + r + 0.015), (-r * 1.0 - 0.2, cs[3][1] + 0.12)]
    for y in (-0.45, 0.45):
        pts = [(x, y, z) for x, z in hull] + [(hull[0][0], y, hull[0][1])]
        K.add_tube(mb, pts, [0.018] * len(pts), 4, lambda k, i: C('chain'), ref_up=(0, 1, 0))
        box(mb, (0, y, cs[5][1] + r + 0.05), (0.06, 0.04, 0.08), 'steel', 2, bevel=0.2)
    return spec('lot_rank2', [('lot_rank2', mb)], budget=650, fp=CELL_FP, view={'width': 3.6})


def lot_rank3():
    mb = K.MB()
    # Palette 1,4 x 1,9 m
    pw, pl, ph = 1.4, 1.9, 0.14
    for x in (-0.6, 0, 0.6):
        box(mb, (x, 0, 0.045), (0.12, pl, 0.09), 'wood', 2, bevel=0)
    for k in range(7):
        y = -pl / 2 + 0.07 + k * (pl - 0.14) / 6
        box(mb, (0, y, 0.115), (pw, 0.12, 0.05), 'wood_light', 3, bevel=0)
    # Stammstapel 4-3-2
    r = 0.15
    z = ph + r
    for row, n in enumerate((4, 3, 2)):
        for i in range(n):
            x = (i - (n - 1) / 2) * 2 * r
            L = 1.8 - (i % 2) * 0.06
            log(mb, x, -L / 2, z, L, r, sides=6, simple=True)
        z += r * 1.732
    # Rungen
    for x in (-0.66, 0.66):
        for y in (-0.6, 0.6):
            box(mb, (x, y, 0.55), (0.06, 0.06, 0.85), 'steel', 2, bevel=0)
    for y in (-0.6, 0.6):
        box(mb, (0, y, 0.95), (1.38, 0.04, 0.04), 'orange', bevel=0)
    return spec('lot_rank3', [('lot_rank3', mb)], budget=650, fp=CELL_FP, view={'width': 3.8})


def container(mb, x, y, z, col, serial, ribs=7, dy=0.0, rot=0.0):
    """Seecontainer 6,06 x 2,44 x 2,59 m (20 Fuss), Laengsachse Y, Tueren hinten (-Y)."""
    L, Wd, H = 6.06, 2.44, 2.59
    M0 = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rot, 4, 'Z')

    def bx(c, s, name, base=3):
        KK.box_m(mb, M0, s, name, base, bevel=0, offset=c)
    bx((0, 0, H / 2), (Wd - 0.06, L - 0.06, H - 0.06), col)
    # Rahmen: Laengstraeger oben/unten, Eckpfosten
    for sx in (-1, 1):
        for zz in (0.06, H - 0.06):
            bx((sx * (Wd / 2 - 0.05), 0, zz), (0.1, L, 0.12), col, 1)
        for sy in (-1, 1):
            bx((sx * (Wd / 2 - 0.08), sy * (L / 2 - 0.08), H / 2), (0.16, 0.16, H), col, 1)
    # Sicken an den Laengsseiten
    for sx in (-1, 1):
        for k in range(ribs):
            yy = -L / 2 + 0.5 + k * (L - 1.0) / (ribs - 1)
            bx((sx * (Wd / 2 - 0.02), yy, H / 2), (0.04, 0.28, H - 0.3), col, 4)
    # Dach-Sicken
    for k in range(3):
        bx((0, -1.8 + k * 1.8, H - 0.02), (Wd - 0.3, 0.3, 0.04), col, 4)
    # Tueren hinten: Fuge, 4 Verriegelungsstangen
    bx((0, -L / 2 + 0.01, H / 2), (0.03, 0.02, H - 0.25), col, 0)
    for xx in (-0.85, -0.3, 0.3, 0.85):
        bx((xx, -L / 2 - 0.01, H / 2), (0.05, 0.04, H - 0.3), 'steel', 2)
        bx((xx + 0.1, -L / 2 - 0.03, 1.2), (0.2, 0.04, 0.04), 'steel', 3)
    # Seriennummer (nur Ziffern) + Strichcode auf Tuer und Seite
    Md = M0 @ Matrix.Translation((0.55, -L / 2 - 0.035, H - 0.45)) @ Matrix.Rotation(math.pi, 4, 'Z')
    W.text(mb, serial, None, 0.16, C('stripe_white'), M=Md)
    Ms = M0 @ Matrix.Translation((Wd / 2 + 0.002, L / 2 - 1.2, H - 0.45)) @ Matrix.Rotation(-math.pi / 2, 4, 'Z')
    W.text(mb, serial, None, 0.16, C('stripe_white'), M=Ms)
    for k, wdt in enumerate((0.02, 0.01, 0.03, 0.01, 0.02, 0.01, 0.01, 0.03)):
        bx((-0.25 - k * 0.045, -L / 2 - 0.013, H - 0.75), (wdt, 0.005, 0.18), 'stripe_white')


def lot_rank4():
    mb = K.MB()
    container(mb, 0, 0, 0, 'container_red', '4829137')
    return spec('lot_rank4', [('lot_rank4', mb)], budget=800, fp=None,
                view={'width': 9.0})


def lot_rank5():
    mb = K.MB()
    container(mb, 0, 0, 0, 'container_blue', '1938402')
    container(mb, 0.06, -0.12, 2.59, 'container_red', '4829137', rot=0.01)
    container(mb, -0.05, 0.08, 5.18, 'container_green', '7710356', rot=-0.015)
    return spec('lot_rank5', [('lot_rank5', mb)], budget=2400, fp=None,
                view={'width': 15.0, 'center': (0, 0, 4.2)})


def all_specs():
    out = [good_log(), good_debarked(), good_bark(), good_planks(), good_chips(),
           good_furniture('chair', (0.6, 1.0, 0.16)), good_furniture('table', (1.0, 1.6, 0.12)),
           good_furniture('cabinet', (0.7, 1.8, 0.22)), good_fine_furniture(), good_pellets(), good_paper(),
           good_securities(), lot_rank1(), lot_rank2(), lot_rank3(), lot_rank4(), lot_rank5()]
    for s in out:
        if s['name'].startswith('lot_rank4') or s['name'].startswith('lot_rank5'):
            # Feldraster des Band-Felds trotzdem in der Vorschau zeigen
            s['footprint'] = None
    return out


if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    reps = W.run_all([all_specs], DIR, 'goods', cols=5, argv=_args)
    bad = []
    for r in reps:
        if r['name'].startswith('good_'):
            if r['max_xyz'][2] > MAX_H + 1e-3 or r['size_xyz'][0] > 1.2 + 1e-3 or abs(r['min_xyz'][2]) > 1e-3:
                bad.append((r['name'], r['size_xyz'], r['min_xyz']))
    print('GOODS_LIMITS', bad)
    print('DONE')
