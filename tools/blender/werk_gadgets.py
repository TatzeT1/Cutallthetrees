"""KAHLSCHLAG – Paket D: Konzern-Gadgets fuer die Hand (CC0, eigene Arbeit).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/werk_gadgets.py -- [noexport] [nopreview] [only=a,b]
Erzeugt assets/models/tools/gadgets/<id>.glb, manifest.json, Einzelvorschauen
docs/art/werk/tools_gadgets/<id>.png und den Bogen docs/art/preview_werk_gadgets.png.

Konventionen wie die Werkzeug-Leiter (tools/blender/ladder_tools_*.py): Meter, Echtmassstab,
Blender Z-up (glTF Y-up), Ursprung = Griffpunkt der rechten Hand, Front/Arbeitsende +Y, oben +Z.
Rig: Bone `root` (vom Kit) > `body` (im Griffpunkt, Bone-Y = Welt +Y -> Bone-Achsen = Weltachsen)
> Teil-Bones (Kopf am Pivot des Teils). Empty `fx` = Ort des Effekts (haengt an `body`).
Actions: idle (48 Frames, nahtloser Atem-Loop), use (Laenge je Gadget, Start == Ende).

seal_stamp        Gummistempel. Stempelflaeche zeigt nach +Y, Schrift dort SPIEGELVERKEHRT (realistisch,
                  erzeugt beim Abdruck lesbare Schrift); lesbares Etikett "NACHHALTIG GEPRUEFT" oben auf
                  dem Holzblock (Blick des Spielers). use 12 Frames: Stoss nach vorn. fx = Stempelflaeche.
green_spray       Spruehdose "NATURGRUEN". Druckknopf `button` (eigenes Objekt, Ursprung an der Kappe,
                  faehrt entlang -Z). use 24 Frames: Daumen drueckt, Dose schwenkt. fx = Duese.
clipboard_kpi     Klemmbrett (liegt in der XY-Ebene, Ursprung = Griff an der Unterkante), steigende Kurve,
                  Haken-Kaestchen. Stift `pen` (Ursprung an der Spitze) hakt das dritte Kaestchen ab,
                  Haken `new_tick` waechst dabei von 0 auf 1 (in idle unsichtbar skaliert).
                  use 36 Frames. fx = drittes Kaestchen.
seedling_pot      Setzling im Plastiktopf, Steckschild "1 VON 1.000.000". Ursprung = Topfmitte (Griff um
                  den Topf). use 48 Frames: feierlich hochhalten, halten, zuruecknehmen. fx = Blattspitze.
megaphone         Megafon mit Pistolengriff, Ursprung im Griff. use 24 Frames: an den Mund, Ansage
                  (Vibration). fx = Mitte der Trichteroeffnung.
golden_chainsaw   Geometrie, Kette, Bones und Actions der Leiter-Kettensaege (ladder_tools_b.build_chainsaw),
                  vergoldet umgefaerbt, Gravur "MITARBEITER DES QUARTALS" beidseitig auf dem Schwert.
                  Actions idle, start, idle_running, strike, inspect; Empties exhaust, hit + fx (= hit).
briefcase_report  Aktenkoffer, Ursprung = Griff. Deckel `lid` (eigenes Objekt, Scharnier unten, Achse X).
                  use 60 Frames: Koffer kippt waagrecht vor den Spieler, Deckel klappt auf, innen
                  Quartalsbericht (Torte: fast alles Gold, ein duenner gruener Rest; Balken steigen), zu.
                  fx = Mitte des Berichts.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.')))))
import importlib  # noqa: E402

import werk_common as W  # noqa: E402

importlib.reload(W)
import ladder_tools_b as LB  # noqa: E402  (laedt tools_fp/kahl_kit neu und schaltet die grosse Palette ein)

KK = W.KK
KK.use_big_palette()
K, C, box = W.K, W.C, W.box
DIR = 'tools/gadgets'
TAU = 2 * math.pi
BUDGET = (0, 1200)


# ------------------------------------------------------------------ Helfer

def tframe(pos, normal, up, mirror=False):
    """Matrix fuer add_text_flat: Text schaut nach `normal`, Oberkante nach `up`."""
    n = Vector(normal).normalized()
    u = Vector(up)
    u = (u - n * u.dot(n)).normalized()
    x = n.cross(u)
    if mirror:
        x = -x
    M = Matrix((x, n, u)).transposed().to_4x4()
    M.translation = Vector(pos)
    return M


def txt(mb, s, pos, h, cell, normal=(0, 1, 0), up=(0, 0, 1), mirror=False):
    return W.text(mb, s, None, h, cell, M=tframe(pos, normal, up, mirror))


def ease(t):
    return W.smooth(t)


def env(t, a=0.25, b=0.75, w=0.25):
    """Huellkurve: 0 -> 1 (bis a), halten, 1 -> 0 (ab b)."""
    return ease(t / a) * (1 - ease((t - b) / w)) if w > 0 else 1.0


def idle_fn(amp=1.0, extra=None):
    def fn(t):
        ph = TAU * t
        p = {'body': {'rot': (0.012 * amp * math.sin(ph), 0.008 * amp * math.sin(2 * ph),
                              0.006 * amp * math.sin(ph + 0.9)),
                      'loc': (0.0, 0.001 * amp * math.sin(2 * ph), 0.0025 * amp * math.sin(ph))}}
        if extra:
            p.update(extra)
        return p
    return fn


BODY = ('body', (0, 0, 0), (0, 0.1, 0), 'root')


def spec(name, parts, empties, use_fn, use_frames, bones=(), idle=None, view=None):
    return {'name': name, 'dir': DIR, 'budget': BUDGET, 'bones': [BODY] + list(bones), 'parts': parts,
            'empties': empties,
            'actions': {'idle': (idle or idle_fn(), 48, True), 'use': (use_fn, use_frames, False)},
            'view': view or {'action': 'idle', 'frame': 1, 'yaw': 145, 'elev': 24}}


# ------------------------------------------------------------------ 1 Stempel

def seal_stamp():
    mb = K.MB()
    Ax = W.axis_M((0, -0.07, 0), (0, 1, 0))      # Drehkoerper entlang +Y
    wood, wl, wd = C('wood', 3), C('wood_light', 4), C('wood_dark', 3)
    # Knauf hinten, Hals, Teller zum Block
    W.lathe(mb, Ax, [(0, 0), (0.022, 0.004), (0.036, 0.022), (0.038, 0.045), (0.03, 0.066), (0.016, 0.078),
                     (0.016, 0.135), (0.026, 0.15), (0.03, 0.158), (0, 0.158)], 10,
            [wd, wood, wood, wl, wood, wood, wd, wd, wd])
    # Holzblock
    box(mb, (0, 0.11, 0), (0.17, 0.045, 0.105), 'wood_light', 3, bevel=0.15)
    box(mb, (0, 0.093, 0), (0.172, 0.006, 0.107), 'wood', 2, bevel=0)
    # Messingband + Gummiplatte
    box(mb, (0, 0.1345, 0), (0.168, 0.004, 0.103), 'gold', bevel=0)
    box(mb, (0, 0.1425, 0), (0.158, 0.012, 0.093), 'seal_red', bevel=0)
    # Stempelschrift spiegelverkehrt, erhaben (Abdruck ist lesbar)
    red = C('label_red')
    txt(mb, 'NACHHALTIG', (0, 0.1487, 0.009), 0.0165, red, mirror=True)
    txt(mb, 'GEPRÜFT', (0, 0.1487, -0.03), 0.0165, red, mirror=True)
    for z in (0.04, -0.04):
        box(mb, (0, 0.1495, z), (0.14, 0.0025, 0.003), 'label_red', bevel=0)
    # lesbares Etikett oben auf dem Block (fuer den Spieler)
    box(mb, (0, 0.11, 0.0535), (0.15, 0.036, 0.002), 'paper', bevel=0)
    txt(mb, 'NACHHALTIG', (0, 0.1185, 0.0548), 0.0085, C('navy', 2), normal=(0, 0, 1), up=(0, 1, 0))
    txt(mb, 'GEPRÜFT', (0, 0.1035, 0.0548), 0.0085, C('label_red'), normal=(0, 0, 1), up=(0, 1, 0))

    def use(t):
        s = math.sin(math.pi * t) ** 1.4
        return {'body': {'loc': (0.0, 0.14 * s, -0.025 * s), 'rot': (-0.12 * s, 0.0, 0.03 * s)}}
    return spec('seal_stamp', [('seal_stamp_body', mb, None, 'body')], [('fx', (0, 0.15, 0), 'body')], use, 12)


# ------------------------------------------------------------------ 2 Spruehdose

CAN_R, CAN_Z0, CAN_Z1 = 0.033, -0.095, 0.095


def green_spray():
    mb = K.MB()
    g, gl, gd = C('green', 3), C('green', 5), C('green', 1)
    st = C('chrome')
    W.lathe(mb, (0, 0, 0), [(0, CAN_Z0), (0.03, CAN_Z0), (CAN_R, CAN_Z0 + 0.006), (CAN_R, CAN_Z0 + 0.02),
                            (CAN_R, CAN_Z1 - 0.03), (CAN_R, CAN_Z1 - 0.012), (0.026, CAN_Z1), (0.012, CAN_Z1 + 0.008),
                            (0, CAN_Z1 + 0.008)], 12,
            [st, st, gd, g, gd, st, st, st])
    # weisses Etikettfeld + Blatt-Emblem + Schrift (zweimal: zum Spieler und zur Seite)
    for ang in (math.radians(55), math.radians(215)):   # Vorschau-Seite und Spieler-Seite
        n0 = len(mb.f)
        KK.add_text_cyl(mb, 'NATURGRÜN', (0, 0), CAN_R, -0.02, 0.013, C('cream', 5), angle_center=ang)
        lx, ly = math.cos(ang) * (CAN_R + 0.001), math.sin(ang) * (CAN_R + 0.001)
        leaf = tframe((lx, ly, 0.028), (lx, ly, 0), (0, 0, 1))
        KK.box_m(mb, leaf @ Matrix.Rotation(0.5, 4, 'Y'), (0.022, 0.002, 0.012), 'plastic_green', bevel=0)
        KK.box_m(mb, leaf, (0.002, 0.002, 0.02), 'green', 1, bevel=0, offset=(0, 0, -0.008))
    for z in (-0.045, 0.012):
        W.cylinder(mb, (0, 0, z), (0, 0, z + 0.004), CAN_R + 0.0008, 12, 'cream', 4, cap=False)
    # Kappe (Spruehkopf-Sockel)
    W.cylinder(mb, (0, 0, CAN_Z1 + 0.006), (0, 0, CAN_Z1 + 0.016), 0.02, 10, 'cream', 4)
    bt = K.MB()
    bz = CAN_Z1 + 0.016
    box(bt, (0, 0.002, bz + 0.013), (0.026, 0.03, 0.026), 'cream', 5, bevel=0.3)
    box(bt, (0, -0.004, bz + 0.0265), (0.02, 0.018, 0.003), 'plastic_green', bevel=0)   # Daumenmulde
    W.cylinder(bt, (0, 0.017, bz + 0.016), (0, 0.021, bz + 0.016), 0.004, 6, 'black')
    piv = (0, 0, bz)

    def use(t):
        e = env(t, 0.15, 0.8, 0.2)
        sw = math.sin(TAU * t) * e
        return {'button': {'loc': (0, -0.006 * e, 0)},
                'body': {'loc': (0.0, 0.03 * e, 0.01 * e), 'rot': (-0.05 * e, 0.0, 0.18 * sw)}}
    return spec('green_spray', [('green_spray_body', mb, None, 'body'), ('button', bt, piv, 'button')],
                [('fx', (0, 0.022, bz + 0.016), 'button')], use, 24,
                bones=[('button', piv, (0, 0, bz + 0.03), 'body')])


# ------------------------------------------------------------------ 3 Klemmbrett

BOX3 = Vector((-0.083, 0.045, 0.001))     # drittes (leeres) Kaestchen


def tick(mb, c, s, cell):
    """Haken aus zwei Balken, flach auf dem Papier (z oben)."""
    c = Vector(c)
    a = c + Vector((-0.007, 0.001, 0)) * s
    m = c + Vector((-0.002, -0.006, 0)) * s
    e = c + Vector((0.009, 0.01, 0)) * s
    for p, q in ((a, m), (m, e)):
        W.beam(mb, (p.x, p.y, c.z + 0.0008), (q.x, q.y, c.z + 0.0008), 0.0028 * s, 0.0012, 'plastic_dark',
               x_hint=(0, 0, 1))


def clipboard_kpi():
    mb = K.MB()
    box(mb, (0, 0.16, -0.003), (0.23, 0.32, 0.006), 'wood_light', 3, bevel=0.3)
    box(mb, (0, 0.148, 0.0005), (0.21, 0.27, 0.001), 'paper', bevel=0)
    box(mb, (0.002, 0.152, 0.0002), (0.21, 0.27, 0.0006), 'cream', 3, bevel=0)   # Blatt darunter
    # Klemme
    box(mb, (0, 0.298, 0.004), (0.11, 0.03, 0.006), 'chrome', bevel=0.3)
    box(mb, (0, 0.309, 0.009), (0.09, 0.012, 0.006), 'steel', 4, bevel=0.3)
    for s in (-1, 1):
        W.cylinder(mb, (s * 0.04, 0.31, 0.013), (s * 0.04, 0.31, 0.017), 0.006, 6, 'chrome')
    W.beam(mb, (-0.035, 0.316, 0.013), (0.035, 0.316, 0.013), 0.004, 0.004, 'chrome', x_hint=(0, 0, 1))
    z = 0.0012
    # Diagramm: Achsen + steigende Kurve + Pfeil
    box(mb, (-0.07, 0.215, z), (0.002, 0.11, 0.0006), 'navy', 2, bevel=0)
    box(mb, (0.005, 0.161, z), (0.152, 0.002, 0.0006), 'navy', 2, bevel=0)
    for k in range(1, 4):
        box(mb, (0.005, 0.161 + k * 0.026, z - 0.0002), (0.15, 0.0008, 0.0004), 'concrete', 5, bevel=0)
    pts = [(-0.065, 0.172), (-0.04, 0.18), (-0.02, 0.177), (0.005, 0.2), (0.025, 0.196), (0.05, 0.235),
           (0.07, 0.262)]
    for p, q in zip(pts, pts[1:]):
        W.beam(mb, (p[0], p[1], z + 0.0005), (q[0], q[1], z + 0.0005), 0.0035, 0.0008, 'plastic_dark',
               x_hint=(0, 0, 1))
    tip = Vector((0.074, 0.268, z + 0.0005))
    d = (Vector((0.07, 0.262, 0)) - Vector((0.05, 0.235, 0))).normalized()
    nrm = Vector((-d.y, d.x, 0))
    idx = [mb.vert(tip + d * 0.008), mb.vert(tip - d * 0.004 + nrm * 0.007), mb.vert(tip - d * 0.004 - nrm * 0.007)]
    mb.face(idx, C('plastic_dark'), False, inside=tip - Vector((0, 0, 0.01)))
    # Haken-Kaestchen + Zeilen
    for i in range(3):
        c = Vector((-0.083, 0.125 - i * 0.04, z))
        for (dx, dy, sx, sy) in ((0, 0.009, 0.02, 0.002), (0, -0.009, 0.02, 0.002), (0.009, 0, 0.002, 0.02),
                                 (-0.009, 0, 0.002, 0.02)):
            box(mb, (c.x + dx, c.y + dy, z), (sx, sy, 0.0006), 'navy', 2, bevel=0)
        for k, L in enumerate((0.13, 0.09)):
            box(mb, (-0.06 + L / 2, c.y + 0.004 - k * 0.009, z), (L, 0.003, 0.0006), 'concrete', 3, bevel=0)
        if i < 2:
            tick(mb, c, 1.0, None)
    # neuer Haken (waechst beim Abhaken)
    nt = K.MB()
    tick(nt, BOX3, 1.0, None)
    # Stift: Spitze im Ursprung des Objekts, liegt schraeg ueber dem Blatt
    pen = K.MB()
    P0 = Vector((-0.02, 0.07, 0.006))
    d = Vector((0.45, -0.55, 0.7)).normalized()
    K.add_tube(pen, [P0, P0 + d * 0.012, P0 + d * 0.02], [0.0005, 0.0035, 0.0045], 6,
               lambda k, i: C('chrome') if i == 0 else C('black'))
    W.cylinder(pen, P0 + d * 0.02, P0 + d * 0.125, 0.0045, 6, 'orange', cap=False)
    W.cylinder(pen, P0 + d * 0.125, P0 + d * 0.14, 0.0045, 6, 'chrome', cap_name='chrome')
    W.beam(pen, P0 + d * 0.105 + Vector((0, 0, 0.0055)), P0 + d * 0.135 + Vector((0, 0, 0.0055)), 0.002, 0.0015,
           'chrome')
    tgt = BOX3 + Vector((0, 0, 0.0012)) - P0

    def use(t):
        # anfahren (0-0.3), Haken zeichnen (0.3-0.6), zurueck (0.7-1)
        go = ease(t / 0.3) * (1 - ease((t - 0.7) / 0.3))
        loc = tgt * go
        tt = max(0.0, min(1.0, (t - 0.3) / 0.3))
        if 0.3 <= t <= 0.6:
            if tt < 0.35:
                q = tt / 0.35
                off = Vector((-0.007, 0.001, 0)).lerp(Vector((-0.002, -0.006, 0)), q)
            else:
                q = (tt - 0.35) / 0.65
                off = Vector((-0.002, -0.006, 0)).lerp(Vector((0.009, 0.01, 0)), q)
            loc = loc + off
        elif t < 0.3:
            loc = loc + Vector((-0.007, 0.001, 0.0)) * go + Vector((0, 0, 0.012 * math.sin(math.pi * t / 0.3)))
        else:
            loc = loc + Vector((0.009, 0.01, 0)) * go + Vector((0, 0, 0.012 * ease((t - 0.6) / 0.1) * go))
        grow = max(0.001, ease((t - 0.3) / 0.3)) * (1 - ease((t - 0.85) / 0.15)) + (0.001 if t >= 1 else 0)
        return {'pen': {'loc': tuple(loc)}, 'new_tick': {'scale': (grow, grow, grow)},
                'body': {'rot': (0.05 * go, 0, 0)}}

    hide = {'new_tick': {'scale': (0.001, 0.001, 0.001)}}
    return spec('clipboard_kpi',
                [('clipboard_kpi_body', mb, None, 'body'), ('pen', pen, tuple(P0), 'pen'),
                 ('new_tick', nt, tuple(BOX3), 'new_tick')],
                [('fx', tuple(BOX3), 'body')], use, 36,
                bones=[('pen', tuple(P0), tuple(P0 + Vector((0, 0.05, 0))), 'body'),
                       ('new_tick', tuple(BOX3), tuple(BOX3 + Vector((0, 0.03, 0))), 'body')],
                idle=idle_fn(extra=hide), view={'action': 'use', 'frame': 16, 'yaw': 160, 'elev': 55})


# ------------------------------------------------------------------ 4 Setzling

def seedling_pot():
    mb = K.MB()
    pb, pl = C('pot_black'), C('rubber')
    # Topf: Ursprung = Topfmitte (Hand umfasst den Topf)
    W.lathe(mb, (0, 0, 0), [(0, -0.045), (0.045, -0.045), (0.058, 0.035), (0.064, 0.036), (0.064, 0.046),
                            (0.058, 0.046), (0.054, 0.04), (0, 0.04)], 12, [pb, pb, pl, pb, pl, pb, C('soil_dark')])
    for k in range(5):
        a = TAU * k / 5 + 0.3
        K.add_shape(mb, K.OCTA, (math.cos(a) * 0.03, math.sin(a) * 0.03, 0.042), (0.008, 0.008, 0.004), None,
                    lambda n: C('soil'), smooth=False)
    # Setzling
    stem = [(0, 0, 0.04), (0.004, 0.002, 0.08), (-0.002, 0.004, 0.12), (0.002, 0.0, 0.155)]
    K.add_tube(mb, stem, [0.0035, 0.003, 0.0025, 0.002], 5, lambda k, i: C('green', 2))
    for z, a, L in ((0.085, 0.4, 0.04), (0.105, 2.6, 0.038), (0.128, 4.4, 0.033), (0.15, 1.2, 0.028)):
        p = Vector((0.003 * math.cos(a), 0.003 * math.sin(a), z))
        dd = Vector((math.cos(a), math.sin(a), 0.45)).normalized()
        K.add_blade(mb, [p, p + dd * L * 0.5, p + dd * L], [0.0, 0.011, 0.0], (-dd.y, dd.x, 0), 0.0015,
                    lambda i, top: C('plastic_green') if top else C('green', 2), droop=0.25)
    K.add_blade(mb, [Vector((0.002, 0, 0.155)), Vector((0.0, 0.004, 0.168)), Vector((-0.002, 0.008, 0.178))],
                [0.0, 0.006, 0.0], (1, 0, 0), 0.0012, lambda i, top: C('plastic_green'), droop=0.1)
    # Steckschild
    box(mb, (0.026, 0.02, 0.06), (0.004, 0.002, 0.05), 'white', 4, bevel=0)
    box(mb, (0.026, 0.021, 0.107), (0.078, 0.003, 0.05), 'white', 4, bevel=0.2)
    box(mb, (0.026, 0.0226, 0.128), (0.078, 0.0006, 0.008), 'green', 3, bevel=0)
    txt(mb, '1 VON', (0.026, 0.0228, 0.104), 0.0085, C('navy', 2))
    txt(mb, '1.000.000', (0.026, 0.0228, 0.088), 0.0085, C('navy', 2))

    def use(t):
        e = env(t, 0.3, 0.75, 0.25)
        wob = math.sin(TAU * 2 * t) * e
        return {'body': {'loc': (-0.03 * e, 0.12 * e, 0.26 * e), 'rot': (0.1 * e, 0.04 * wob, 0.35 * e)}}
    return spec('seedling_pot', [('seedling_pot_body', mb, None, 'body')], [('fx', (-0.002, 0.008, 0.18), 'body')],
                use, 48)


# ------------------------------------------------------------------ 5 Megafon

def megaphone():
    mb = K.MB()
    HZ = 0.075                       # Trichterachse ueber dem Griff
    Ax = W.axis_M((0, -0.08, HZ), (0, 1, 0))
    wh, wd, og, bl = C('cream', 4), C('cream', 2), C('orange'), C('black')
    W.lathe(mb, Ax, [(0, -0.012), (0.03, -0.012), (0.036, 0.0), (0.036, 0.06), (0.042, 0.075), (0.06, 0.16),
                     (0.09, 0.27), (0.128, 0.37), (0.134, 0.385), (0.122, 0.385), (0.05, 0.25), (0, 0.24)], 14,
            [bl, bl, wh, og, wh, wh, wh, og, og, C('blech_dark'), C('blech_dark')])
    # Mundstueck
    W.lathe(mb, W.axis_M((0, -0.08, HZ), (0, -1, 0)), [(0, 0), (0.03, 0), (0.034, 0.02), (0.028, 0.03), (0, 0.03)],
            10, [bl, bl, bl, bl])
    # Pistolengriff + Abzug + Batteriefach
    W.beam(mb, (0, -0.015, -0.055), (0, 0.01, 0.045), 0.03, 0.035, 'black', x_hint=(1, 0, 0))
    box(mb, (0, 0.0, 0.05), (0.04, 0.09, 0.03), 'black', bevel=0.3)
    box(mb, (0, 0.03, 0.02), (0.012, 0.014, 0.03), 'orange', bevel=0.2)
    W.beam(mb, (0, 0.03, 0.003), (0, 0.055, 0.035), 0.012, 0.008, 'black')
    box(mb, (0, 0.11, HZ - 0.04), (0.05, 0.08, 0.02), 'cream', 3, bevel=0.3)
    # Schulterriemen-Oesen
    for y in (-0.05, 0.2):
        W.cylinder(mb, (-0.004, y, HZ + 0.045), (0.004, y, HZ + 0.045), 0.008, 6, 'chrome')

    def use(t):
        e = env(t, 0.25, 0.8, 0.2)
        v = math.sin(TAU * 6 * t) * e
        return {'body': {'loc': (-0.04 * e, -0.03 * e, 0.12 * e + 0.0015 * v),
                         'rot': (0.08 * e + 0.006 * v, 0.0, 0.12 * e)}}
    return spec('megaphone', [('megaphone_body', mb, None, 'body')], [('fx', (0, 0.305, HZ), 'body')], use, 24)


# ------------------------------------------------------------------ 7 Aktenkoffer

HINGE = Vector((0, 0, -0.40))


def pie(mb, c, r, parts, y, sides=24):
    """Tortendiagramm in der XZ-Ebene, schaut nach +Y. parts: [(Anteil, Farbname, herausgeruckt)]."""
    c = Vector(c)
    a0 = math.pi / 2
    for frac, col, out in parts:
        n = max(1, int(round(frac * sides)))
        a1 = a0 - TAU * frac
        mid = (a0 + a1) / 2
        off = Vector((math.cos(mid), 0, math.sin(mid))) * out
        cc = c + off
        ctr = mb.vert((cc.x, y, cc.z))
        rim = [mb.vert((cc.x + math.cos(a0 + (a1 - a0) * k / n) * r, y, cc.z + math.sin(a0 + (a1 - a0) * k / n) * r))
               for k in range(n + 1)]
        for k in range(n):
            mb.face([ctr, rim[k], rim[k + 1]], C(col), False, inside=(cc.x, y - 0.01, cc.z))
        a0 = a1


def briefcase_report():
    mb = K.MB()
    lid = K.MB()
    X0, X1, Z0, Z1, T = -0.22, 0.22, -0.40, -0.06, 0.055
    xc, zc, w, h = 0.0, (Z0 + Z1) / 2, X1 - X0, Z1 - Z0
    # Unterschale (Wanne): Rueckwand + Rand
    box(mb, (xc, -T + 0.005, zc), (w, 0.01, h), 'wood_dark', 3, bevel=0.2)
    for (cx, cz, sx, sz) in ((xc, Z0 + 0.006, w, 0.012), (xc, Z1 - 0.006, w, 0.012), (X0 + 0.006, zc, 0.012, h),
                             (X1 - 0.006, zc, 0.012, h)):
        box(mb, (cx, -T / 2, cz), (sx, T, sz), 'wood_dark', 2, bevel=0)
    box(mb, (xc, -0.0005, Z1 - 0.003), (w + 0.004, 0.003, 0.006), 'gold', bevel=0)
    box(mb, (xc, -T + 0.0115, zc), (w - 0.03, 0.002, h - 0.03), 'coffee', bevel=0)   # Futter
    # Griff (Ursprung = Griffmitte)
    W.beam(mb, (-0.055, 0, -0.004), (0.055, 0, -0.004), 0.018, 0.022, 'black', x_hint=(0, 1, 0))
    for s in (-1, 1):
        W.beam(mb, (s * 0.06, 0, -0.004), (s * 0.06, 0, Z1 + 0.002), 0.014, 0.018, 'black', x_hint=(1, 0, 0))
        box(mb, (s * 0.06, 0, Z1 + 0.004), (0.03, 0.03, 0.008), 'gold', bevel=0.2)
    # Fuesse + Scharniere
    for s in (-1, 1):
        box(mb, (s * 0.15, -T / 2, Z0 - 0.004), (0.02, 0.02, 0.008), 'black', bevel=0)
        W.cylinder(mb, (s * 0.12 - 0.02, 0, Z0), (s * 0.12 + 0.02, 0, Z0), 0.006, 6, 'gold')
    # Quartalsbericht in der Unterschale
    py = -T + 0.013
    box(mb, (xc, py, zc), (0.38, 0.002, 0.3), 'paper', bevel=0)
    fy = py + 0.0012
    box(mb, (xc, fy, Z1 - 0.035), (0.3, 0.001, 0.01), 'navy', 3, bevel=0)              # Kopfzeile (ohne Text)
    pie(mb, (-0.085, 0, -0.23), 0.075,
        [(0.80, 'gold', 0.0), (0.16, 'navy', 0.0), (0.04, 'plastic_green', 0.012)], fy + 0.0006)
    for k, hgt in enumerate((0.04, 0.06, 0.09, 0.13, 0.18)):
        box(mb, (0.04 + k * 0.032, fy, Z0 + 0.065 + hgt / 2), (0.022, 0.001, hgt), 'gold' if k < 4 else 'orange',
            bevel=0)
    box(mb, (0.105, fy, Z0 + 0.06), (0.17, 0.001, 0.003), 'navy', 2, bevel=0)
    # Deckel (Wanne, Scharnier unten), Schloesser oben
    box(lid, (xc, T - 0.005, zc), (w, 0.01, h), 'wood_dark', 4, bevel=0.2)
    for (cx, cz, sx, sz) in ((xc, Z0 + 0.006, w, 0.012), (xc, Z1 - 0.006, w, 0.012), (X0 + 0.006, zc, 0.012, h),
                             (X1 - 0.006, zc, 0.012, h)):
        box(lid, (cx, T / 2, cz), (sx, T, sz), 'wood_dark', 3, bevel=0)
    for s in (-1, 1):
        box(lid, (s * 0.13, T + 0.003, Z1 - 0.025), (0.04, 0.008, 0.03), 'gold', bevel=0.2)
        box(lid, (s * 0.13, T + 0.0075, Z1 - 0.025), (0.012, 0.002, 0.01), 'gold_dark', bevel=0)
    box(lid, (xc, T - 0.0115, zc), (w - 0.03, 0.002, h - 0.03), 'coffee', bevel=0)
    # Innenseite Deckel: zweites Blatt, Linie nach oben + gruener Aufkleber
    ly = T - 0.013
    box(lid, (xc, ly, zc), (0.36, 0.002, 0.28), 'paper', bevel=0)
    pts = [(-0.14, -0.35), (-0.08, -0.32), (-0.03, -0.3), (0.03, -0.24), (0.08, -0.2), (0.14, -0.11)]
    for p, q in zip(pts, pts[1:]):
        W.beam(lid, (p[0], ly - 0.0015, p[1]), (q[0], ly - 0.0015, q[1]), 0.008, 0.001, 'gold_dark', x_hint=(0, 1, 0))
    for k in range(4):
        box(lid, (0.0, ly - 0.0013, -0.35 + k * 0.08), (0.3, 0.0008, 0.0015), 'concrete', 5, bevel=0)
    K.add_shape(lid, K.OCTA, (0.12, ly - 0.002, -0.33), (0.016, 0.001, 0.011), None, lambda n: C('plastic_green'),
                smooth=False)

    def use(t):
        tilt = ease(t / 0.3) * (1 - ease((t - 0.8) / 0.2))
        op = ease((t - 0.3) / 0.2) * (1 - ease((t - 0.68) / 0.12))
        return {'body': {'rot': (math.radians(88) * tilt, 0, 0), 'loc': (-0.02 * tilt, -0.08 * tilt, 0.12 * tilt)},
                'lid': {'rot': (0, math.radians(-112) * op, 0)}}
    s = spec('briefcase_report', [('briefcase_report_body', mb, None, 'body'), ('lid', lid, tuple(HINGE), 'lid')],
             [('fx', (-0.03, py + 0.01, -0.23), 'body')], use, 60,
             bones=[('lid', tuple(HINGE), tuple(HINGE + Vector((0.1, 0, 0))), 'body')],
             view={'action': 'use', 'frame': 36, 'yaw': 200, 'elev': 50, 'center': (0, 0.12, 0.1), 'width': 0.75})
    return s


# ------------------------------------------------------------------ 6 Goldene Kettensaege

GOLD_MAP = {'ochre': 'gold', 'cream': 'gold_light', 'coral': 'gold_dark', 'concrete': 'gold_light',
            'chrome': 'gold_light', 'navy': 'black'}


def recolor(obj, mapping):
    pal = KK.PAL
    G = KK.GRID
    rev = {}
    for name, r in pal.fam.items():
        for c in range(8):
            rev[(r, c)] = (name, c)
    for name, rc in pal.misc.items():
        rev[rc] = (name, None)
    me = obj.data
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        u, v = uv[poly.loop_indices[0]].uv
        cell = (int(v * G), int(u * G))
        name, shade = rev.get(cell, (None, None))
        if name not in mapping:
            continue
        tgt = mapping[name]
        if pal.has_family(tgt):
            nc = pal.cell(tgt, shade if shade is not None else 3)
        else:
            nc = pal.cell(tgt)
            if shade is not None and name not in ('navy',):   # Helligkeit grob erhalten
                nc = pal.cell({True: 'gold_dark', False: tgt}[shade <= 1]) if shade <= 1 else (
                    pal.cell('gold_light') if shade >= 5 else nc)
        nu, nv = (nc[1] + 0.5) / G, (nc[0] + 0.5) / G
        for li in poly.loop_indices:
            uv[li].uv = (nu, nv)


def golden_chainsaw(do_export=True, do_preview=True):
    W.TEXT_FACES.clear()
    arm, parts, empties = LB.build_chainsaw()
    for o in parts:
        recolor(o, GOLD_MAP)
    # Gravur beidseitig auf dem Schwert (dunkles Gold), Plakette am Gehaeuse
    eng = K.MB()
    yc = (0.25 + LB.YN) / 2 - 0.01
    hb = LB.RC
    cell = C('gold_dark')
    for sx in (-1,):   # Seite zum Spieler (Kamera links der rechten Hand)
        box(eng, (sx * 0.0062, yc, LB.ZC), (0.0012, 0.17, 0.05), 'gold_light', bevel=0)   # Gravurfeld
        txt(eng, 'MITARBEITER', (sx * 0.0069, yc, LB.ZC + 0.006), 0.0115, cell, normal=(sx, 0, 0))
        txt(eng, 'DES QUARTALS', (sx * 0.0069, yc, LB.ZC - 0.016), 0.0115, cell, normal=(sx, 0, 0))
    box(eng, (-0.0665, 0.19, -0.11), (0.004, 0.07, 0.03), 'gold_dark', bevel=0)
    box(eng, (-0.0686, 0.19, -0.11), (0.001, 0.06, 0.022), 'gold_light', bevel=0)
    eobj = KK.build(eng, 'engraving')
    KK.attach(eobj, arm, 'body')
    parts = parts + [eobj]
    hit = next(e for e in empties if e.name == 'hit')
    fx = KK.empty('fx', hit.matrix_world.translation.copy(), arm, 'body')
    empties = empties + [fx]
    budget = (0, 2500)   # Leiter-Kettensaege ~1950 + Gravur; Gadget-Budget 1.200 hier nicht einhaltbar
    r = KK.report(parts, budget[1], arm)
    r['budget'] = list(budget)
    r['ok'] = r['tris'] <= budget[1]
    r['part_tris'] = {o.name: K.tri_count(o) for o in parts}
    r['checks'] = {'engraving': W.mesh_checks(eobj, eng)}
    r['empties'] = {e.name: [round(v, 3) for v in e.matrix_world.translation] for e in empties}
    r['pivots'] = {o.name: [round(v, 3) for v in o.matrix_world.translation] for o in parts}
    if do_export:
        KK.rest_pose(arm)
        path = os.path.join(W.MODELS, DIR, 'golden_chainsaw.glb')
        os.makedirs(os.path.dirname(path), exist_ok=True)
        KK.export([arm] + parts + empties, path, animations=True)
        r['glb'] = KK.verify_glb(path)
        r['glb'].pop('nodes', None)
    if do_preview:
        sp = {'name': 'golden_chainsaw', 'dir': DIR, 'actions': {'idle_running': 1},
              'view': {'action': 'idle_running', 'frame': 2, 'yaw': 250, 'elev': 15, 'width': 0.75,
                                  'center': (0, 0.42, -0.1)}}
        r['preview'] = W.render_preview(sp, arm, parts, r)
    r['name'] = 'golden_chainsaw'
    print('REPORT golden_chainsaw', r)
    return r


# ------------------------------------------------------------------ Main

def shell_flips():
    """Je zusammenhaengende Schale (>= 4 Flaechen, ohne Vertex-Verschmelzen) recalc_face_normals:
    Anzahl Flaechen, die umklappen wuerden (0 = alle Schalen zeigen nach aussen)."""
    out = {}
    for o in bpy.data.objects:
        if o.type != 'MESH' or o.name.startswith('prev_'):
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        seen, bad, where = set(), 0, []
        for f0 in bm.faces:
            if f0.index in seen:
                continue
            reg, stack = [], [f0]
            seen.add(f0.index)
            while stack:
                g = stack.pop()
                reg.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h.index not in seen:
                            seen.add(h.index)
                            stack.append(h)
            if len(reg) < 4:
                continue
            before = {f.index: f.normal.copy() for f in reg}
            bmesh.ops.recalc_face_normals(bm, faces=reg)
            n = sum(1 for f in reg if f.normal.dot(before[f.index]) < 0)
            if n:
                bad += n
                where.append((len(reg), n, [round(c, 3) for c in reg[0].calc_center_median()]))
        bm.free()
        if bad:
            out[o.name] = (bad, where[:5])
    return out


BUILDERS = [seal_stamp, green_spray, clipboard_kpi, seedling_pot, megaphone, 'golden_chainsaw', briefcase_report]


def run(argv):
    import json
    only = [a[5:] for a in argv if a.startswith('only=')]
    only = only[0].split(',') if only else None
    do_export, do_preview = 'noexport' not in argv, 'nopreview' not in argv
    reports = []
    for b in BUILDERS:
        name = b if isinstance(b, str) else b.__name__
        if only and name not in only:
            continue
        if b == 'golden_chainsaw':
            r = golden_chainsaw(do_export, do_preview)
        else:
            sp = b()
            r = W.build_model(sp, do_export, do_preview)
            r['name'] = sp['name']
        r['shell_flips'] = shell_flips()
        print('FLIPS', r['name'], r['shell_flips'])
        reports.append(r)
    print('SUMMARY', json.dumps([(r['name'], r['tris'], r['ok'], r['actions'],
                                  {k: v for k, v in r['checks'].items() if any(v.values())}) for r in reports]))
    if do_export and not only:
        W.write_manifest(DIR, reports)
    if do_preview and not only:
        W.contact_sheet([r['preview'] for r in reports], os.path.join(W.ART, 'preview_werk_gadgets.png'), 4)


if __name__ == '__main__':
    run(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    print('DONE')
