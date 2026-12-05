"""Cut All the Trees - Basis-Umbau, Asset-Session A4 (Welt + Basis-Deko) nach den Referenzblaettern
docs/art/ref/<ordner>/sheet.png (2026-12-05). Eigene Arbeit, CC0, prozedural. Nicht im Spiel verdrahtet.

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_a4.py -- [noexport] [<name> ...]
Ohne Namen werden alle gebaut. Namen: world_intake landing_pad_arrival tool_stand_base gym_s1 gym_s4

Erzeugt (Konventionen wie Werk-Kit: Meter, Blender Z-up, Front +Y = Godot -Z, Ursprung unten mittig, 256er
Bau-Palette `build_palette`, flache Farben; Emission = eigene Objekte bzw. Material-Slot "kit_mat_emit"):
  assets/models/world/world_intake.glb        Annahmestelle (<= 3000 Dreiecke)
      Objekte: world_intake (Plattform, Gehaeuse, Rampe, Rohr, Kiste mit Waage, Ampelpfosten, Holzstapel),
               hopper (Trichter, Drehpunkt = Trichtermitte), hopper_logs (Stapel im Trichter, gleicher Drehpunkt),
               pipe_ring (leuchtender Rohrrand, emissiv), lamp_green, lamp_red (emissiv)
      Empties: unload_point (Crew steht, Blick +Y zum Trichter), hopper_drop (Trichtermitte oben, hier
               verschwindet das Holz), pipe_mouth (Rohrmuendung vorn)
  assets/models/world/landing_pad_arrival.glb Landepad mit Teleporter-Ring (<= 3000)
      Objekte: landing_pad_arrival (Beton, Warnstreifen, Platten, Pfosten, Kabel), ring (Ring, nur Emission),
               pylon_lights (Pfostenlichter, emissiv)
      Empties: spawn_point (Pad-Mitte oben, Blick +Y)
  assets/models/base/tool_stand_base.glb      Werkzeugstand der Basis (<= 2500)
      Empties: vendor_point (Haendler steht seitlich neben der Theke, Blick +Y), interact_point (Spieler vorn)
  assets/models/base/base_gym_s1_{mat,shelf,mirror,weights}.glb und base_gym_s4_{mat,shelf,posters,dumbbells}.glb
      Gym-Ecke-Deko (je <= 400 Dreiecke), nach base_gym_s1 / base_gym_s4; Rueckseite an der Wand = y 0 (Mitte
      der Wandflaeche), Front +Y, Ursprung am Boden. Die Geraete selbst bleiben in assets/models/gym.
Zusaetzlich eine Vorschau-GLB je Gym-Stufe unter build/tmp_a4/ (nur fuer ref_compare.py, kein Asset).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(_HERE, '..', '..'))
sys.path.insert(0, _HERE)
import werk_common as W  # noqa: E402

KK, K = W.KK, W.K
# Eine Einzelfarbe (Teleporter-Cyan der Referenzen) nur in DIESEN Modellen anhaengen; kahl_kit.py bleibt unberuehrt
if not any(n == 'a4_cyan' for n, _ in KK.BIG_SINGLES):
    KK.BIG_SINGLES.append(('a4_cyan', '45e8f8'))
KK.use_big_palette()
C = KK.C
TAU = 2 * math.pi
V = Vector
CYAN = C('a4_cyan', emit=True)
TMP = os.path.join(ROOT, 'build', 'tmp_a4')


# ------------------------------------------------------------------ Helfer

def bx(mb, c, s, name, base=3, emit=False, rot=0.0):
    W.box(mb, c, s, name, base, bevel=0, rot=rot, emit=emit)


def bm(mb, a, b, w, d, name, base=3, hint=(1, 0, 0)):
    W.beam(mb, a, b, w, d, name, base, hint)


def cyl(mb, a, b, r, sides, name, base=3, cap=True, cap_name=None):
    W.cylinder(mb, a, b, r, sides, name, base, cap, None, cap_name)


def ngon(mb, c, axis, length, r, sides, name, base=3, phase=0.0):
    """Gerades n-Eck-Prisma (Deckel als n-Eck, billig) um c, Achse axis."""
    ax = V(axis).normalized()
    u = ax.cross(V((0, 0, 1)))
    if u.length < 0.1:
        u = ax.cross(V((1, 0, 0)))
    u.normalize()
    v = ax.cross(u)
    c = V(c)
    pts = [c - ax * length / 2 + (u * math.cos(TAU * k / sides + phase) + v * math.sin(TAU * k / sides + phase)) * r
           for k in range(sides)]
    W.prism(mb, pts, ax * length, name, base)


def frustum_shell(mb, cx, cy, z0, h0, z1, h1, th, c_out, c_in, c_top=None):
    """Quadratischer Trichter (Halbkante h0 unten, h1 oben), Wand der Dicke th, innen sichtbar."""
    def ring(z, h):
        return [mb.vert((cx + sx * h, cy + sy * h, z)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    A, B = ring(z0, h0), ring(z1, h1)
    Ci, Di = ring(z1, h1 - th), ring(z0, h0 - th)
    zm = (z0 + z1) / 2
    for i in range(4):
        j = (i + 1) % 4
        mb.face([A[i], A[j], B[j], B[i]], c_out, inside=V((cx, cy, zm)))
        idx = [Di[i], Di[j], Ci[j], Ci[i]]
        cen = sum((mb.v[k] for k in idx), V()) / 4
        mb.face(idx, c_in, inside=V((cx + (cen.x - cx) * 3, cy + (cen.y - cy) * 3, cen.z)))
        if c_top is not None:
            idx = [B[i], B[j], Ci[j], Ci[i]]
            cen = sum((mb.v[k] for k in idx), V()) / 4
            mb.face(idx, c_top, inside=cen - V((0, 0, 1)))


def log(mb, a, b, r=0.22, sides=8):
    cyl(mb, a, b, r, sides, 'bark', 3, True, 'debarked_end')


def finish(spec_name, dir_name, parts, empties, budget, noexport):
    spec = {'name': spec_name, 'dir': dir_name, 'budget': (0, budget), 'parts': parts, 'empties': empties}
    return W.build_model(spec, do_export=not noexport, do_preview=False)


# ------------------------------------------------------------------ 1. Annahmestelle

PL = 0.14      # Oberkante Bodenplatte
HC = (0.0, -0.3)   # Trichter-/Gehaeusemitte (x, y)


def build_intake(noexport):
    body, hop, logs, ring, lg, lr = (K.MB() for _ in range(6))
    # Bodenplatte (warmer Beton), Fugen, Schrauben
    bx(body, (0, 0, PL / 2), (4.4, 4.4, PL), 'cream', 1)
    bx(body, (0, 0.9, PL + 0.002), (4.3, 0.03, 0.004), 'cream', 0)
    bx(body, (-0.6, 0, PL + 0.002), (0.03, 4.3, 0.004), 'cream', 0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            ngon(body, (sx * 1.95, sy * 1.95, PL + 0.03), (0, 0, 1), 0.06, 0.11, 6, 'werk_navy', 3)
    # Gehaeuse + Beine + Streben
    GT = 1.7
    bx(body, (HC[0], HC[1], (PL + GT) / 2), (1.5, 1.3, GT - PL), 'werk_green', 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(body, (HC[0] + sx * 0.78, HC[1] + sy * 0.68, (PL + GT + 0.12) / 2), (0.24, 0.24, GT + 0.12 - PL),
               'werk_green_dark', 3)
        bx(body, (HC[0] + sx * 0.77, HC[1], 0.95), (0.03, 0.2, 1.2), 'werk_orange', 3)
        for z in (0.4, 0.85, 1.3, 1.65):
            bx(body, (HC[0] + sx * 0.78, HC[1] + 0.68 + 0.13, z), (0.08, 0.03, 0.08), 'steel', 4)
    bx(body, (HC[0], HC[1] + 0.69, 0.5), (1.34, 0.05, 0.24), 'werk_green_dark', 3)
    bx(body, (HC[0], HC[1] - 0.69, 0.5), (1.34, 0.05, 0.24), 'werk_green_dark', 3)
    bx(body, (HC[0], HC[1] + 0.667, 1.52), (1.0, 0.03, 0.22), 'coal', 2)     # Auswurfschlitz
    # Foerderrampe: Bett, orange Schienen, Rollen
    p0, p1 = V((0, 0.42, 1.62)), V((0, 1.4, 1.42))
    bm(body, p0, p1, 0.84, 0.08, 'werk_green_dark', 3)
    for sx in (-1, 1):
        bm(body, p0 + V((sx * 0.47, 0, 0.1)), p1 + V((sx * 0.47, 0, 0.1)), 0.08, 0.24, 'werk_orange', 3)
    for k in range(6):
        c = p0.lerp(p1, (k + 0.6) / 6.4) + V((0, 0, 0.085))
        cyl(body, c - V((0.4, 0, 0)), c + V((0.4, 0, 0)), 0.085, 8, 'werk_navy_light', 3, False)
    # Rohr als 90-Grad-Bogen: kommt unter dem Rampenende senkrecht herunter und knickt zur Muendung (Referenz)
    R, RZ = 0.6, 0.74
    M = W.axis_M((0, 0, RZ), (0, 1, 0))
    Rb, yv, zt = 0.8, 1.0, 1.54      # Biegeradius, Y der senkrechten Achse, Hoehe des Bogenanfangs
    arc = [V((0, yv + Rb * (1 - math.cos(math.radians(t))), zt - Rb * math.sin(math.radians(t))))
           for t in range(0, 91, 15)]
    path = [V((0, yv, zt + 0.16))] + arc + [V((0, 2.04, RZ))]
    K.add_tube(body, path, [R] * len(path), 12, lambda k, i: C('werk_navy', 2 + (i % 2)), phase=math.pi / 12,
               cap_start_cell=C('coal', 2))
    for i in (1, len(path) - 2):     # Flanschbaender mit Schrauben am Bogenanfang und vor der Muendung
        c = path[i]
        t = (path[i + 1] - path[i - 1]).normalized()
        for k in range(6):
            a = TAU * k / 6
            u = t.cross(V((1, 0, 0))).normalized() if abs(t.x) < 0.9 else V((0, 1, 0))
            w = t.cross(u)
            bx(body, c + (u * math.cos(a) + w * math.sin(a)) * (R + 0.04), (0.07, 0.07, 0.07), 'steel', 4)
    W.lathe(body, M, [(R, 1.82), (R + 0.06, 1.82), (R + 0.06, 1.98), (R, 1.98)], 12,
            [C('werk_navy_light', 4), C('werk_navy_light'), C('werk_navy_light', 4)])
    # dunkler Tunnel an der Muendung: geschlossene duenne Schale, Innenflaeche zeigt nach +Y
    W.lathe(body, M, [(0, 1.58), (0.5, 1.58), (0.5, 2.04), (0.46, 2.04), (0.46, 1.62), (0, 1.62)], 12,
            [C('coal', 1)] * 5)
    bx(body, (0, 1.9, PL + 0.08), (1.1, 0.3, 0.16), 'werk_green_dark', 3)     # Sattel unter der Muendung
    # leuchtender Rohrrand (eigenes Objekt)
    W.lathe(ring, M, [(R + 0.06, 2.04), (R + 0.06, 2.14), (0.46, 2.14), (0.46, 2.04)], 12, [CYAN, CYAN, CYAN])
    # Trichter: untere Huelle, gelbes Warnband mit schwarzen Streifen, Rand; Holz darin
    z0, zb, z1 = 1.75, 2.6, 3.0
    h = lambda z: 0.55 + 0.45 * (z - z0) / (z1 - z0)     # Halbkante bei Hoehe z
    frustum_shell(hop, HC[0], HC[1], z0, 0.55, zb, h(zb), 0.07, C('werk_navy'), C('werk_navy', 2))
    frustum_shell(hop, HC[0], HC[1], zb, h(zb), z1, h(z1), 0.07, C('signal', 3), C('signal', 2), C('coal', 3))
    for side in ('+Y', '-Y', '+X', '-X'):
        for k in range(6):
            u = -0.8 + 0.32 * k
            za, zb2 = zb + 0.03, z1 - 0.03

            def pt(uu, z, o=0.012, side=side):
                hh = h(z) + o
                return {'+Y': V((HC[0] + uu, HC[1] + hh, z)), '-Y': V((HC[0] + uu, HC[1] - hh, z)),
                        '+X': V((HC[0] + hh, HC[1] + uu, z)), '-X': V((HC[0] - hh, HC[1] + uu, z))}[side]
            bm(hop, pt(u - 0.14, za), pt(u + 0.14, zb2), 0.1, 0.012, 'coal', 3,
               (1, 0, 0) if side in ('+Y', '-Y') else (0, 1, 0))
    for x, z, dy in ((-0.55, 2.62, 0.0), (-0.18, 2.62, 0.08), (0.2, 2.62, -0.06), (0.57, 2.62, 0.04), (0.0, 2.92, 0.0)):
        a = V((HC[0] + x, HC[1] - 0.7 + dy, z))
        log(logs, a, a + V((0, 1.4, 0)), 0.2)
    # Ampel (rechts vorn): Sockel, Pfosten, Kopf, Blenden, Lampen
    ax_, ay_ = 1.7, 0.35
    bx(body, (ax_, ay_, PL + 0.3), (0.34, 0.34, 0.6), 'werk_orange', 3)
    bx(body, (ax_, ay_, PL + 0.6 + 0.5), (0.13, 0.13, 1.0), 'werk_green_dark', 3)
    bx(body, (ax_, ay_, 2.2), (0.34, 0.26, 0.86), 'werk_navy', 3)
    for z in (2.38, 2.0):
        bx(body, (ax_, ay_ + 0.12, z + 0.15), (0.3, 0.12, 0.035), 'werk_navy_light', 3)
    bx(lg, (ax_, ay_ + 0.135, 2.38), (0.2, 0.03, 0.2), 'plastic_green', 3, emit=True)
    bx(lr, (ax_, ay_ + 0.135, 2.0), (0.2, 0.03, 0.2), 'red', 3, emit=True)
    # Kiste mit Waage (aus Sicht +Y rechts: -X) und Holzstapel
    cx_, cy_ = -1.45, -0.5
    bx(body, (cx_, cy_, PL + 0.475), (1.0, 0.9, 0.95), 'wood', 3)
    bx(body, (cx_, cy_, PL + 0.95 + 0.035), (1.1, 1.0, 0.07), 'wood_light', 3)
    for k in range(4):
        bx(body, (cx_ - 0.375 + 0.25 * k, cy_ + 0.452, PL + 0.475), (0.02, 0.01, 0.9), 'wood_dark', 3)
    for k in range(3):
        bx(body, (cx_ + 0.502, cy_ - 0.25 + 0.25 * k, PL + 0.475), (0.01, 0.02, 0.9), 'wood_dark', 3)
    zt = PL + 1.02
    bx(body, (cx_, cy_, zt + 0.04), (0.34, 0.24, 0.08), 'werk_green_dark', 3)
    bx(body, (cx_, cy_, zt + 0.28), (0.05, 0.05, 0.4), 'werk_green_dark', 3)
    bx(body, (cx_, cy_, zt + 0.5), (0.8, 0.05, 0.05), 'gold', 3)
    for sx in (-1, 1):
        px = cx_ + sx * 0.37
        for dx in (-0.1, 0.1):
            bx(body, (px + dx * 0.8, cy_, zt + 0.37), (0.008, 0.008, 0.27), 'gold_dark', 3)
        W.lathe(body, (px, cy_, zt + 0.2), [(0, -0.06), (0.18, -0.05), (0.22, 0.0), (0.2, 0.0), (0.16, -0.035), (0, -0.035)], 8,
                [C('gold', 3), C('gold', 3), C('gold', 4), C('gold', 4), C('gold', 5)])
    log(body, V((-1.8, 1.0, PL + 0.22)), V((-0.7, 1.0, PL + 0.22)), 0.22)
    log(body, V((-1.8, 1.46, PL + 0.22)), V((-0.7, 1.46, PL + 0.22)), 0.22)
    log(body, V((-1.8, 1.23, PL + 0.6)), V((-0.7, 1.23, PL + 0.6)), 0.22)
    piv = (HC[0], HC[1], 2.4)
    return finish('world_intake', 'world',
                  [('world_intake', body, None), ('hopper', hop, piv), ('hopper_logs', logs, piv),
                   ('pipe_ring', ring, None), ('lamp_green', lg, None), ('lamp_red', lr, None)],
                  [('unload_point', (0, -1.75, PL)), ('hopper_drop', (HC[0], HC[1], 2.7)),
                   ('pipe_mouth', (0, 2.14, RZ))], 3000, noexport)


# ------------------------------------------------------------------ 2. Landepad

def build_pad(noexport):
    body, ring, pl = K.MB(), K.MB(), K.MB()
    ZT = 0.46     # Plattenoberkante
    # Fundamentring (niedrig) + Wand mit Warnstreifen (24 Flaechen, abwechselnd gelb/schwarz)
    W.lathe(body, (0, 0, 0), [(3.5, 0.0), (3.5, 0.1), (3.3, 0.1)], 24, [C('concrete', 3), C('concrete', 5)])
    K.add_tube(body, [V((0, 0, 0.1)), V((0, 0, 0.38))], [3.2, 3.2], 24,
               lambda k, i: C('signal', 3) if k % 2 == 0 else C('coal', 2), phase=TAU / 48)
    # Randwulst und Platte: Wulst aussen, Wand innen, dunkle Platte, Mittelscheibe
    W.lathe(body, (0, 0, 0), [(3.2, 0.38), (3.2, 0.52), (2.95, 0.52), (2.95, ZT), (1.65, ZT), (0, ZT)], 24,
            [C('concrete', 4), C('concrete', 6), C('concrete', 2), C('blech_dark', 3), C('blech_dark', 2)],
            phase=TAU / 48)
    # Plattenfugen: radiale Linien und Mittelkreis
    for k in range(12):
        a = TAU * k / 12 + TAU / 24
        d = V((math.cos(a), math.sin(a), 0))
        bm(body, d * 1.0 + V((0, 0, ZT + 0.003)), d * 2.9 + V((0, 0, ZT + 0.003)), 0.035, 0.006, 'coal', 2, (0, 0, 1))
    # Eckpfosten: Stahlplatte, dunkler Koerper mit gelben Seitenblechen, gelbe Kappe, Lampengehaeuse + Lichtwuerfel
    for k in range(4):
        a = TAU * (k + 0.5) / 4
        d = V((math.cos(a), math.sin(a), 0))
        origin = d * 3.07 + V((0, 0, 0.52))
        tang = (-d.y, d.x, 0)

        def pbox(dz, size, name, base=3, emit=False, mbx=body, dr=0.0, dt=0.0, origin=origin, d=d, tang=tang):
            c = origin + V((0, 0, dz)) - d * dr + V(tang) * dt
            KK.box_m(mbx, K.frame_matrix(c, -d, tang), size, name, base, bevel=0, emit=emit)
        pbox(0.03, (0.62, 0.52, 0.06), 'steel', 4)
        pbox(0.37, (0.46, 0.4, 0.62), 'werk_navy', 3)
        for sgn in (-1, 1):
            pbox(0.45, (0.07, 0.46, 0.5), 'signal', 3, dt=sgn * 0.265)
        pbox(0.72, (0.52, 0.46, 0.07), 'signal', 3)
        pbox(0.8, (0.26, 0.26, 0.1), 'steel', 3)
        pbox(0.92, (0.18, 0.18, 0.14), 'a4_cyan', 3, emit=True, mbx=pl)
        pbox(0.4, (0.3, 0.03, 0.3), 'steel', 4, dr=0.215)
        pbox(0.4, (0.16, 0.03, 0.16), 'a4_cyan', 3, emit=True, mbx=pl, dr=0.23)
    # Plattenrand: dunkle Fuge als Kreis, damit die Platte gegliedert wirkt
    W.lathe(body, (0, 0, 0), [(2.55, ZT + 0.004), (2.47, ZT + 0.004)], 24, [C('coal', 2)], phase=TAU / 48)
    # Kabel zum Annahme-Trichter: dicker, in Kurven, mit Anschlusskasten und gelben Klemmen
    pts = [V((3.3, 0, 0.32)), V((3.7, 0.05, 0.2)), V((4.1, 0.3, 0.14)), V((4.5, 0.58, 0.14)), V((4.9, 0.5, 0.14)),
           V((5.3, 0.6, 0.14))]
    K.add_tube(body, pts, [0.12] * len(pts), 8, lambda k, i: C('coal', 2 + (k % 2)), cap_cell=C('coal', 3))
    bx(body, (3.42, 0, 0.3), (0.3, 0.5, 0.34), 'werk_navy', 3)
    bx(body, (3.42, 0, 0.5), (0.34, 0.54, 0.06), 'signal', 3)
    for cx_, cy_ in ((4.1, 0.3), (4.9, 0.5)):
        bx(body, (cx_, cy_, 0.17), (0.16, 0.34, 0.3), 'signal', 3)
    # Ring: leuchtend, eigenes Objekt
    W.lathe(ring, (0, 0, 0), [(2.0, ZT + 0.0), (2.0, ZT + 0.05), (1.72, ZT + 0.05), (1.72, ZT)], 32,
            [CYAN, CYAN, CYAN], phase=TAU / 64)
    return finish('landing_pad_arrival', 'world', [('landing_pad_arrival', body, None), ('ring', ring, None),
                                                    ('pylon_lights', pl, None)],
                  [('spawn_point', (0, 0, ZT + 0.05))], 3000, noexport)


# ------------------------------------------------------------------ 3. Werkzeugstand

CT = 1.02       # Theken-Oberkante


def tool_prism(mb, pts_xz, y, th, name, base=3):
    W.prism(mb, [V((x, y, z)) for x, z in pts_xz], V((0, th, 0)), name, base)


def build_stand(noexport):
    mb, lamp = K.MB(), K.MB()
    # Palettenunterbau, 5 Lagen
    for i in range(5):
        z0 = i * 0.19
        for x in (-1.55, 0.0, 1.55):
            bx(mb, (x, 0, z0 + 0.075), (0.14, 1.3, 0.15), 'wood', 2)
        for y in (-0.5, 0.0, 0.5):
            bx(mb, (0, y, z0 + 0.17), (3.3, 0.3, 0.04), 'wood_dark' if i % 2 else 'wood', 4)
    bx(mb, (0, 0, 0.47), (3.1, 1.0, 0.9), 'coal', 2)      # dunkler Kern: Luecken zwischen den Paletten wirken tief
    bx(mb, (0, 0, CT - 0.035), (3.4, 1.34, 0.07), 'wood_light', 4)
    # Rueckwand, Lochplatte mit Loechern
    bx(mb, (0, -0.66, CT + 0.875), (3.3, 0.04, 1.75), 'wood_light', 2)
    bx(mb, (0, -0.625, 1.85), (3.0, 0.03, 1.15), 'wood_light', 3)
    for ix in range(15):
        for iz in range(5):
            x, z = -1.4 + 0.2 * ix, 1.38 + 0.2 * iz
            W.quad(mb, [V((x - 0.015, -0.6094, z - 0.015)), V((x + 0.015, -0.6094, z - 0.015)),
                        V((x + 0.015, -0.6094, z + 0.015)), V((x - 0.015, -0.6094, z + 0.015))],
                   C('wood', 1), V((x, -2, z)))
    # Pfosten, Rahmen
    for sx in (-1, 1):
        bx(mb, (sx * 1.62, -0.68, CT + 0.89), (0.14, 0.14, 1.78), 'werk_green', 3)
        bm(mb, V((sx * 1.72, -0.75, 2.78)), V((sx * 1.72, 0.3, 2.52)), 0.07, 0.07, 'wood_dark', 3)
        bm(mb, V((sx * 1.6, 0.25, 2.5)), V((sx * 1.62, -0.6, 2.0)), 0.05, 0.05, 'wood_dark', 2)
    # Markise: 14 Streifen, Volant
    A, B = V((0, -0.8, 2.84)), V((0, 0.32, 2.56))
    for k in range(14):
        x = -1.75 + 0.125 + 0.25 * k
        col = ('stripe_red', 3) if k % 2 == 0 else ('stripe_white', 3)
        bm(mb, A + V((x, 0, 0)), B + V((x, 0, 0)), 0.25, 0.05, col[0], col[1])
        bx(mb, (x, 0.33, 2.47), (0.25, 0.04, 0.2), col[0], col[1])
    # Tafel (leer), Lampe mit Schnur
    bx(mb, (-0.9, -0.6, 2.2), (0.7, 0.04, 0.45), 'wood_dark', 3)
    bx(mb, (-0.9, -0.575, 2.2), (0.62, 0.02, 0.37), 'chalk', 3)
    lx, ly, lz = 0.35, -0.12, 2.02
    bx(mb, (lx, ly, 2.43), (0.025, 0.025, 0.42), 'black', 3)
    W.lathe(lamp, (lx, ly, lz), [(0.26, 0.0), (0.24, 0.05), (0.12, 0.17), (0.06, 0.2)], 10, [C('werk_navy', 3)] * 3)
    W.lathe(lamp, (lx, ly, lz), [(0.25, 0.0), (0.235, 0.045), (0.115, 0.16), (0.055, 0.19)], 10, [C('light')] * 3)
    W.lathe(lamp, (lx, ly, lz + 0.01), [(0, 0.0), (0.18, 0.0)], 10, [C('light', emit=True)])
    # Werkzeuge an der Lochplatte (Ansicht von vorn: links = +X): Axt, Beil, Saege, Kettensaege, Zange, Zahnstocher
    Y = -0.605
    ym = Y + 0.015
    x0 = 1.05
    bm(mb, V((x0, ym, 1.35)), V((x0, ym, 2.15)), 0.05, 0.03, 'wood', 3)
    bx(mb, (x0, ym, 2.12), (0.14, 0.05, 0.12), 'werk_navy', 3)
    tool_prism(mb, [(x0 + 0.07, 2.04), (x0 + 0.2, 1.98), (x0 + 0.2, 2.28), (x0 + 0.07, 2.2)], Y, 0.03, 'steel', 5)
    x0 = 0.6
    bm(mb, V((x0, ym, 1.45)), V((x0, ym, 1.95)), 0.04, 0.03, 'wood', 3)
    bx(mb, (x0, ym, 1.93), (0.11, 0.045, 0.09), 'werk_navy', 3)
    tool_prism(mb, [(x0 + 0.055, 1.88), (x0 + 0.15, 1.84), (x0 + 0.15, 2.04), (x0 + 0.055, 2.0)], Y, 0.03, 'steel', 5)
    x0 = 0.12

    def left(z):
        return x0 - 0.1 + 0.06 * (z - 1.35) / 0.7
    saw = [(x0 + 0.05, 1.35), (x0 + 0.1, 2.05), (left(2.05), 2.05)]
    for k in range(7, 0, -1):
        z = 1.35 + 0.1 * k
        saw += [(left(z - 0.05) - 0.03, z - 0.05), (left(z - 0.1), z - 0.1)]
    tool_prism(mb, saw, Y, 0.03, 'steel', 4)
    bx(mb, (x0 + 0.08, ym, 2.17), (0.1, 0.05, 0.2), 'werk_orange', 3)
    x0 = -0.4
    bx(mb, (x0 - 0.1, ym, 1.72), (0.3, 0.05, 0.2), 'orange', 3)
    bx(mb, (x0 - 0.1, ym, 1.86), (0.2, 0.05, 0.05), 'werk_navy', 3)
    bx(mb, (x0 + 0.27, ym, 1.72), (0.52, 0.03, 0.08), 'werk_navy', 3)
    bx(mb, (x0 + 0.27, ym + 0.0, 1.72), (0.54, 0.015, 0.1), 'steel', 5)
    bx(mb, (x0 - 0.27, ym, 1.68), (0.05, 0.04, 0.16), 'werk_navy', 3)
    x0 = -0.9
    bm(mb, V((x0 - 0.05, ym, 1.3)), V((x0 + 0.02, ym, 1.65)), 0.035, 0.03, 'werk_navy', 3)
    bm(mb, V((x0 + 0.05, ym, 1.3)), V((x0 - 0.02, ym, 1.65)), 0.035, 0.03, 'werk_navy', 3)
    bm(mb, V((x0 - 0.02, ym, 1.65)), V((x0 + 0.03, ym, 1.92)), 0.03, 0.03, 'steel', 5)
    bm(mb, V((x0 + 0.02, ym, 1.65)), V((x0 - 0.03, ym, 1.92)), 0.03, 0.03, 'steel', 5)
    tool_prism(mb, [(-1.3, 1.3), (-1.25, 1.62), (-1.25, 2.0), (-1.3, 2.32), (-1.35, 2.0), (-1.35, 1.62)], Y, 0.03,
               'wood_light', 5)
    # Wandborde links/rechts mit Dosen, Stiftebox und Werkzeugkasten auf der Theke
    for z in (1.75, 2.05):
        bx(mb, (1.45, -0.5, z), (0.22, 0.2, 0.03), 'wood', 3)
        for dx in (-0.05, 0.05):
            cyl(mb, V((1.45 + dx, -0.5, z + 0.015)), V((1.45 + dx, -0.5, z + 0.115)), 0.04, 6, 'orange' if dx < 0 else 'cream', 3)
    bx(mb, (-1.45, -0.42, CT + 0.07), (0.16, 0.1, 0.14), 'werk_green', 3)
    for dx in (-0.05, 0.0, 0.05):
        bx(mb, (-1.45 + dx, -0.42, CT + 0.2), (0.02, 0.02, 0.2), 'wood_light', 4)
    bx(mb, (1.1, -0.2, CT + 0.09), (0.4, 0.24, 0.18), 'werk_green', 3)
    bx(mb, (1.1, -0.2, CT + 0.19), (0.42, 0.26, 0.03), 'werk_green_dark', 3)
    bx(mb, (1.1, -0.07, CT + 0.11), (0.06, 0.02, 0.06), 'steel', 5)
    bx(mb, (1.1, -0.2, CT + 0.22), (0.14, 0.03, 0.03), 'werk_navy', 3)
    return finish('tool_stand_base', 'base', [('tool_stand_base', mb, None), ('lamp_glow', lamp, None)],
                  [('interact_point', (0, 1.45, 0)), ('vendor_point', (2.1, 0.1, 0))], 2500, noexport)


# ------------------------------------------------------------------ 4. Gym-Deko

def mat_tiles(mb, base, accent, led=False):
    """Bodenmatte 2,4 x 1,6 m aus 3 x 2 Kacheln (Fugen), optional LED-Randleiste."""
    for ix in range(3):
        for iy in range(2):
            bx(mb, (-0.8 + 0.8 * ix, -0.4 + 0.8 * iy, 0.02), (0.785, 0.785, 0.04),
               base, 3 if (ix + iy) % 2 == 0 else 2)
    if led:
        for s in (-1, 1):
            bx(mb, (0, s * 0.835, 0.025), (2.5, 0.03, 0.01), 'light', 3, emit=True)
            bx(mb, (s * 1.235, 0, 0.025), (0.03, 1.7, 0.01), 'light', 3, emit=True)
    return mb


def s1_mat():
    mb = K.MB()
    mat_tiles(mb, 'tire', 'rust')
    for x, y, sx, sy in ((-0.9, 0.2, 0.3, 0.2), (0.5, -0.45, 0.4, 0.15), (1.0, 0.4, 0.2, 0.25), (-0.2, -0.3, 0.25, 0.2)):
        bx(mb, (x, y, 0.041), (sx, sy, 0.004), 'rust', 2)
    for x in (-0.4, 0.4):
        bx(mb, (x, 0.0, 0.041), (0.05, 1.5, 0.004), 'signal', 3)
    return mb


def s1_shelf():
    mb = K.MB()
    for x in (-0.9, 0.9):
        for y in (-0.22, 0.22):
            bx(mb, (x, y, 1.0), (0.06, 0.06, 2.0), 'werk_green_dark', 3)
    for z in (0.4, 1.0, 1.6):
        for y in (-0.22, 0.22):
            bx(mb, (0, y, z), (1.86, 0.05, 0.1), 'orange', 3)
        bx(mb, (0, 0, z + 0.04), (1.8, 0.46, 0.03), 'wood', 3)
    bx(mb, (-0.45, 0.0, 0.62), (0.55, 0.4, 0.3), 'wood_light', 3)
    bx(mb, (0.4, 0.0, 0.58), (0.5, 0.38, 0.22), 'container_green', 3)
    bx(mb, (-0.2, 0.0, 1.2), (0.45, 0.36, 0.3), 'cardboard', 3)
    bx(mb, (0.5, 0.0, 1.17), (0.4, 0.34, 0.24), 'cardboard_dark', 3)
    bx(mb, (0.45, 0.0, 1.8), (0.5, 0.38, 0.3), 'container_green', 3)
    bx(mb, (-0.5, 0.0, 1.78), (0.4, 0.3, 0.25), 'wood', 3)
    bx(mb, (-0.55, 0.0, 0.84), (0.5, 0.02, 0.012), 'rust', 2)
    return mb


def s1_mirror():
    mb = K.MB()
    bx(mb, (0, 0.03, 1.3), (1.1, 0.06, 1.9), 'wood_dark', 3)
    bx(mb, (0, 0.062, 1.3), (0.96, 0.01, 1.76), 'glass', 3)
    for dx, w in ((-0.2, 0.1), (0.05, 0.05), (0.25, 0.08)):
        bm(mb, V((dx - 0.25, 0.07, 0.6)), V((dx + 0.25, 0.07, 1.9)), w, 0.005, 'light', 4)
    bm(mb, V((0.2, 0.072, 1.9)), V((0.0, 0.072, 1.45)), 0.01, 0.004, 'steel', 2)
    bm(mb, V((0.0, 0.072, 1.45)), V((0.18, 0.072, 1.2)), 0.01, 0.004, 'steel', 2)
    for sx, sz in ((-1, 1), (1, -1)):
        bx(mb, (sx * 0.5, 0.075, 1.3 + sz * 0.82), (0.16, 0.012, 0.05), 'stripe_white', 3, rot=sx * 0.5)
    bx(mb, (-0.38, 0.065, 0.6), (0.3, 0.012, 0.012), 'rust', 2)
    for sx in (-1, 1):
        bx(mb, (sx * 0.4, 0.2, 0.2), (0.08, 0.3, 0.4), 'wood', 2)    # Stuetzklotz am Boden
    return mb


def s1_weights():
    mb = K.MB()
    for sx in (-1, 1):
        for sy in (-1, 1):
            bx(mb, (sx * 0.88, sy * 0.18, 0.5), (0.05, 0.05, 1.0), 'rust', 3)
        bx(mb, (sx * 0.88, 0, 0.03), (0.07, 0.5, 0.06), 'rust', 2)
    for z in (0.45, 0.95):
        for sy in (-1, 1):
            cyl(mb, V((-0.95, sy * 0.18, z)), V((0.95, sy * 0.18, z)), 0.03, 6, 'steel', 3, False)
    cols = (('orange', 3), ('white', 3), ('container_green', 3), ('container_blue', 3))
    for k, z in enumerate((0.45, 0.95)):
        for j, x in enumerate((-0.6, -0.42, 0.42, 0.6)):
            c = cols[(j + 2 * k) % 4]
            ngon(mb, (x, 0.0, z), (1, 0, 0), 0.1, 0.17 if k == 0 else 0.15, 8, c[0], c[1])
    return mb


def s4_mat():
    mb = K.MB()
    mat_tiles(mb, 'coal', 'light', led=True)
    return mb


def s4_shelf():
    mb = K.MB()
    for z in (1.2, 1.75):
        bx(mb, (0, 0.15, z), (1.6, 0.3, 0.04), 'wood_light', 4)
        for x in (-0.65, 0.65):
            bx(mb, (x, 0.12, z - 0.06), (0.04, 0.24, 0.08), 'chrome', 3)
    bx(mb, (-0.45, 0.15, 1.265), (0.4, 0.26, 0.09), 'cream', 4)
    bx(mb, (-0.45, 0.15, 1.35), (0.38, 0.24, 0.08), 'white', 4)
    bx(mb, (-0.43, 0.15, 1.43), (0.36, 0.22, 0.08), 'cream', 4)
    for x in (0.05, 0.2, 0.35):
        cyl(mb, V((x, 0.15, 1.22)), V((x, 0.15, 1.42)), 0.035, 6, 'glass', 4, False)
        bx(mb, (x, 0.15, 1.44), (0.04, 0.04, 0.04), 'werk_navy', 3)
    cyl(mb, V((0.62, 0.12, 1.22)), V((0.62, 0.12, 1.34)), 0.05, 6, 'werk_navy', 3)
    bx(mb, (-0.1, 0.15, 1.9), (0.3, 0.26, 0.2), 'white', 3)
    for k in range(5):
        a = TAU * k / 5
        bm(mb, V((-0.1, 0.15, 2.0)), V((-0.1 + 0.17 * math.cos(a), 0.15 + 0.12 * math.sin(a), 2.3)), 0.07, 0.015, 'green', 3,
           (0, 0, 1))
    cyl(mb, V((0.5, 0.15, 1.77)), V((0.5, 0.15, 1.97)), 0.04, 6, 'glass', 4, False)
    bx(mb, (0.5, 0.15, 1.99), (0.04, 0.04, 0.04), 'werk_navy', 3)
    return mb


def s4_posters():
    mb = K.MB()
    y0 = 0.015
    sp = [(-1.15, 'werk_green'), (0.0, 'orange'), (1.15, 'werk_navy')]
    for x, col in sp:
        bx(mb, (x, 0.0, 1.7), (0.9, 0.03, 1.35), col, 3)
        bx(mb, (x, -0.005, 1.7), (0.96, 0.02, 1.41), 'white', 4)
    x = -1.15
    tool_prism(mb, [(x - 0.4, 1.1), (x - 0.1, 1.5), (x + 0.15, 1.1)], y0, 0.012, 'cream', 4)
    tool_prism(mb, [(x - 0.05, 1.1), (x + 0.2, 1.4), (x + 0.4, 1.1)], y0, 0.012, 'cream', 3)
    ngon(mb, (x - 0.05, y0 + 0.006, 1.95), (0, 1, 0), 0.012, 0.15, 8, 'cream', 4)
    x = 0.0
    tool_prism(mb, [(x - 0.3, 1.3), (x + 0.2, 1.9), (x + 0.2, 1.7), (x + 0.32, 1.7), (x + 0.32, 2.15),
                    (x - 0.05, 2.15), (x - 0.05, 2.0), (x - 0.35, 1.35)], y0, 0.012, 'cream', 4)
    x = 1.15
    ngon(mb, (x, y0 + 0.006, 1.95), (0, 1, 0), 0.012, 0.18, 8, 'cream', 4)
    for z in (1.4, 1.2):
        tool_prism(mb, [(x - 0.35, z), (x - 0.18, z + 0.1), (x, z), (x + 0.18, z + 0.1), (x + 0.35, z),
                        (x + 0.35, z - 0.07), (x + 0.18, z + 0.03), (x, z - 0.07), (x - 0.18, z + 0.03),
                        (x - 0.35, z - 0.07)], y0, 0.012, 'steel', 6)
    return mb


def s4_dumbbells():
    mb = K.MB()
    for sx in (-1, 1):
        bx(mb, (sx * 0.62, 0, 0.32), (0.05, 0.4, 0.64), 'black', 3)
    for z in (0.3, 0.62):
        bx(mb, (0, 0, z), (1.3, 0.34, 0.025), 'black', 3)
    bx(mb, (0, -0.19, 0.33), (1.3, 0.03, 0.62), 'black', 2)
    for tier, z in enumerate((0.3, 0.62)):
        for k in range(3):
            x = -0.4 + 0.4 * k
            y = 0.0
            zc = z + 0.06
            for dx in (-0.1, 0.1):
                ngon(mb, (x + dx, y, zc), (1, 0, 0), 0.07, 0.065, 6, 'chrome', 3)
            cyl(mb, V((x - 0.1, y, zc)), V((x + 0.1, y, zc)), 0.018, 4, 'steel', 3, False)
    return mb


# Name -> (Bauer, Zeilenbudget)
GYM = {
    's1': [('base_gym_s1_mat', s1_mat), ('base_gym_s1_shelf', s1_shelf), ('base_gym_s1_mirror', s1_mirror),
           ('base_gym_s1_weights', s1_weights)],
    's4': [('base_gym_s4_mat', s4_mat), ('base_gym_s4_shelf', s4_shelf), ('base_gym_s4_posters', s4_posters),
           ('base_gym_s4_dumbbells', s4_dumbbells)],
}


def build_gym(stage, noexport):
    reps = []
    for name, fn in GYM[stage]:
        reps.append(finish(name, 'base', [(name, fn(), None)], [], 400, noexport))
    # Vorschau-GLB (alle vier nebeneinander) fuer ref_compare.py
    KK.clear_scene()
    objs = []
    for (name, fn), off in zip(GYM[stage], ((-2.2, 0), (0.2, 0), (2.2, 0), (4.4, 0))):
        mb = fn()
        mb.v[:] = [v + V((off[0], 0, 0)) for v in mb.v]
        objs.append(KK.build(mb, 'prev_' + name))
    os.makedirs(TMP, exist_ok=True)
    KK.export(objs, os.path.join(TMP, 'gym_%s_preview.glb' % stage), animations=False)
    return reps


BUILDERS = {'world_intake': build_intake, 'landing_pad_arrival': build_pad, 'tool_stand_base': build_stand,
            'gym_s1': lambda n: build_gym('s1', n), 'gym_s4': lambda n: build_gym('s4', n)}

if __name__ == '__main__':
    _args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    _names = [a for a in _args if a in BUILDERS] or list(BUILDERS)
    for _n in _names:
        BUILDERS[_n]('noexport' in _args)
    print('DONE')
