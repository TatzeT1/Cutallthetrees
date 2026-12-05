"""Cut All the Trees – Figuren Gruppe B nach den Referenzblaettern docs/art/ref/<ordner>/sheet.png (2026-12-04).
Eigene Arbeit, CC0.

Aufruf (aus dem Repo-Wurzelverzeichnis, headless):
    blender -b --factory-startup --python tools/blender/figuren_b.py -- <id>[,<id>...]
ids: worker_intern, beaver, woodpecker, squirrel, termite

Baut die Figuren mit dem Tier-Rig aus scripts/blender/neue_stufen.py (ein Mesh, starre Gewichte je Knochen,
256er-Bau-Palette) neu. Fuer die Tiere bleiben Knochennamen, Actions (idle/walk/work), Empties (mouth,
work_target), Ursprung (Boden, Mitte), Blickrichtung (+Y) und Groesse wie bisher, damit CrewAnimals/CrewFigures
unveraendert passen (Arbeitsziel = Mund beim ersten Treffer ~ CrewPlan.ANIMAL_REACH).
worker_intern (Praktikant) ist neu: gleiches Rig-Schema (root/body/head/arm_l/arm_r/leg_l/leg_r), Actions
idle/walk/work, Empties tool (Saegeblatt) und work_target -> assets/models/crew/worker_intern.glb.
Vergleichsbilder danach mit tools/blender/ref_compare.py.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(globals().get('__file__', globals().get('SCRIPT_PATH', '.'))))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'scripts', 'blender'))
import neue_stufen as N  # noqa: E402

K, KK = N.K, N.KK
C, ell, tube, Rig, loop_act, pulse = N.C, N.ell, N.tube, N.Rig, N.loop_act, N.pulse
Z = Vector((0, 0, 1))
TAU = 2 * math.pi
GEN = 'tools/blender/figuren_b.py'

GREEN, GREEN_D, GREEN_L = 'werk_green', 'werk_green_dark', 'werk_green_light'
ORANGE, NAVY = 'werk_orange', 'werk_navy'


def box(mb, c, s, col, base=3, bevel=0.0, emit=False):
    KK.box(mb, c, s, col, base, bevel=bevel, emit=emit)


def boxm(mb, M, s, col, base=3, bevel=0.0, offset=(0, 0, 0)):
    KK.box_m(mb, M, s, col, base, bevel=bevel, offset=offset)


def hard_hat(mb, c, r, h, sides=10, brim_front=0.35, lite=False):
    """Bauhelm nach Referenz: facettierte Kuppel, umlaufende Krempe mit Schirm vorn (+Y), Mittelgrat.
    c = Mitte der Helmunterkante."""
    c = Vector(c)
    KK.cyl(mb, c, c + Z * h * 0.45, r, sides, 'signal', r2=r * 0.96, cap=False)
    KK.cyl(mb, c + Z * h * 0.45, c + Z * h * 0.82, r * 0.96, sides, 'signal', r2=r * 0.78, cap=False, base=4)
    KK.cyl(mb, c + Z * h * 0.82, c + Z * h, r * 0.78, sides, 'signal', r2=r * 0.42, base=4)
    KK.cyl(mb, c - Z * h * 0.04, c + Z * h * 0.07, r * 1.16, sides, 'signal', base=2)
    # Schirm vorn
    box(mb, c + Vector((0, r * (1.0 + brim_front * 0.5), h * 0.015)), (r * 1.3, r * brim_front * 1.4, h * 0.09),
        'signal', 2, bevel=0.0 if lite else 0.3)
    # Mittelgrat als Bogen ueber die Kuppel (vorn -> hinten)
    pts = []
    nk = 4 if lite else 7
    for k in range(nk):
        th = math.radians(-72 + 144 * k / (nk - 1))
        pts.append(c + Vector((0, r * 0.97 * math.sin(th), h * 0.08 + h * 0.93 * math.cos(th))))
    tube(mb, pts, [r * 0.11] * nk, 4 if lite else 6, 'signal', 4)


def hivis(mb, a, b, radii, sides=8, stripes=(0.55,), sw=0.16):
    """Warnweste (werk_orange) mit Reflexstreifen: offener Schlauch, Rumpf fuellt die Enden."""
    N.vest(mb, a, b, radii, sides=sides, stripes=stripes, sw=sw, col=ORANGE)


# ------------------------------------------------------------------ B1) Praktikant

IN_SHOULDER = 0.25
IN_SH_Z = 1.06
IN_HIP = 0.62
IN_ARM_DIR = (math.sin(math.radians(22)), 0.05, -math.cos(math.radians(22)))


def arm_pts(s, d0, d1):
    d = Vector((s * IN_ARM_DIR[0], IN_ARM_DIR[1], IN_ARM_DIR[2])).normalized()
    a = Vector((s * IN_SHOULDER, 0.0, IN_SH_Z))
    return a + d * d0, a + d * d1, d


def build_worker_intern():
    """Toy-Proportionen nach Referenz: Kopf+Helm ~1/3 der Hoehe, kurze kraeftige Beine, grosse Stiefel."""
    rig = Rig('worker_intern')
    body, head = K.MB(), K.MB()
    arms, legs = {}, {}
    # Rumpf: Latzhose unten, weisses T-Shirt oben, Latz mit Tasche, Traeger mit gelben Schnallen
    box(body, (0, 0, 0.66), (0.44, 0.3, 0.2), GREEN, bevel=0.25)
    box(body, (0, 0, 0.83), (0.43, 0.29, 0.2), GREEN, bevel=0.2)
    box(body, (0, 0, 1.0), (0.45, 0.29, 0.22), 'white', bevel=0.35)
    box(body, (0, 0.135, 0.89), (0.3, 0.03, 0.27), GREEN, bevel=0.15)                # Latz
    box(body, (0, 0.153, 0.87), (0.16, 0.012, 0.12), GREEN_D, bevel=0.0)             # Latztasche
    box(body, (0, 0.157, 0.935), (0.16, 0.012, 0.02), GREEN_L, bevel=0.0)            # Taschenkante
    box(body, (0, -0.135, 0.87), (0.3, 0.03, 0.24), GREEN, bevel=0.15)               # Rueckenlatz
    for s in (-1, 1):
        box(body, (s * 0.1, 0.143, 1.04), (0.055, 0.03, 0.08), GREEN, bevel=0.0)    # Traeger vorn
        box(body, (s * 0.1, 0.16, 1.025), (0.05, 0.016, 0.04), 'signal', 4)         # Schnalle
        box(body, (s * 0.1, 0.0, 1.105), (0.06, 0.3, 0.02), GREEN, bevel=0.0)       # ueber die Schulter
        box(body, (s * 0.1, -0.147, 1.02), (0.06, 0.02, 0.18), GREEN, bevel=0.0)    # Traeger hinten
        box(body, (s * 0.12, -0.152, 0.7), (0.11, 0.012, 0.1), GREEN_D, bevel=0.0)  # Gesaesstasche
        box(body, (s * 0.222, 0.03, 0.68), (0.012, 0.1, 0.09), GREEN_D, bevel=0.0)  # Seitentasche
    KK.cyl(body, (0, 0, 1.08), (0, 0, 1.16), 0.07, 8, 'skin')                         # Hals
    # Kopf: abgerundeter Wuerfel, Haare hinten/seitlich, Punktaugen, Ohren, Helm
    hc = Vector((0, 0.01, 1.33))
    box(head, hc, (0.38, 0.35, 0.36), 'skin', bevel=0.34)
    box(head, hc + Vector((0, -0.075, 0.0)), (0.398, 0.22, 0.25), 'wood_dark', bevel=0.32)
    box(head, hc + Vector((0, 0.15, 0.11)), (0.3, 0.07, 0.05), 'wood_dark', bevel=0.3)  # Pony
    for s in (-1, 1):
        box(head, hc + Vector((s * 0.19, 0.075, 0.03)), (0.025, 0.06, 0.09), 'wood_dark', bevel=0.0)  # Koteletten
        box(head, hc + Vector((s * 0.197, 0.0, -0.01)), (0.035, 0.06, 0.085), 'skin', 2, bevel=0.3)  # Ohren
        box(head, hc + Vector((s * 0.075, 0.177, -0.01)), (0.04, 0.012, 0.058), NAVY, bevel=0.3)  # Augen
    hard_hat(head, hc + Vector((0, 0.005, 0.13)), 0.22, 0.29, sides=12, brim_front=0.4)
    # Beine: kurz und kraeftig, umgeschlagener Saum, grosse Stiefel navy mit brauner Sohle
    for s, side in ((-1, 'l'), (1, 'r')):
        lg = K.MB()
        tube(lg, [(s * 0.11, 0.0, 0.66), (s * 0.115, 0.0, 0.42), (s * 0.12, 0.0, 0.24)], [0.115, 0.112, 0.11], 8,
             GREEN, 3, cap=False)
        tube(lg, [(s * 0.12, 0.0, 0.16), (s * 0.12, 0.0, 0.27)], [0.122, 0.122], 8, GREEN_D, 3)  # Saum
        box(lg, (s * 0.125, 0.04, 0.1), (0.22, 0.34, 0.15), NAVY, bevel=0.3)
        box(lg, (s * 0.125, 0.14, 0.08), (0.205, 0.14, 0.11), NAVY, 2, bevel=0.35)  # Kappe
        box(lg, (s * 0.125, 0.05, 0.02), (0.235, 0.375, 0.04), 'wood', 3, bevel=0.1)
        legs[side] = lg
    # Arme: Aermel, Unterarm, Handschuh mit Stulpe, Saege rechts (+X)
    for s, side in ((-1, 'l'), (1, 'r')):
        a = K.MB()
        p0, p1, d = arm_pts(s, -0.03, 0.15)
        tube(a, [p0, p1], [0.085, 0.08], 8, 'white', 3)
        p0, p1, _ = arm_pts(s, 0.1, 0.24)
        tube(a, [p0, p1], [0.06, 0.057], 6, 'skin', 3, cap=False)
        p0, p1, _ = arm_pts(s, 0.24, 0.36)
        tube(a, [p0, p1], [0.057, 0.055], 6, 'skin', 3, cap=False)
        p0, p1, _ = arm_pts(s, 0.34, 0.42)
        tube(a, [p0, p1], [0.072, 0.07], 8, 'wood', 3)                               # Stulpe
        hp, _, _ = arm_pts(s, 0.49, 0.6)
        M = K.frame_matrix(hp, d, x_hint=(1, 0, 0))
        boxm(a, M, (0.12, 0.15, 0.1), 'wood_dark', 3, bevel=0.35)                    # Faust
        boxm(a, M, (0.04, 0.08, 0.045), 'wood_dark', 3, bevel=0.3, offset=(-s * 0.045, -0.03, 0.05))  # Daumen
        if side == 'r':
            saw(a, hp)
        arms[side] = a
    rig.bone('body', (0, 0, IN_HIP))
    rig.bone('head', (0, 0, 1.13), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('arm_' + side, (s * IN_SHOULDER, 0, IN_SH_Z), 'body')
        rig.bone('leg_' + side, (s * 0.11, 0, IN_HIP), 'root')
        rig.add('arm_' + side, arms[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    arm, obj = rig.build()

    def idle(t):
        b = math.sin(TAU * t)
        return {'body': {'loc': (0, 0, 0.006 * math.sin(TAU * 2 * t)), 'rot': (0, 0.02 * b, 0)},
                'head': {'rot': (0.05 * math.sin(TAU * 2 * t), 0, 0.32 * math.sin(TAU * t) * pulse(t - 0.25, 1))},
                'arm_l': {'rot': (0.05 * b, 0, -0.03 * b)}, 'arm_r': {'rot': (-0.05 * b, 0, 0.03 * b)}}

    def walk(t):
        s = math.sin(TAU * t)
        return {'root': {'loc': (0, 0, 0.02 * abs(math.cos(TAU * t)))},
                'body': {'rot': (0.04, 0, 0.06 * s)},
                'head': {'rot': (0, 0, -0.05 * s)},
                'leg_l': {'rot': (0.5 * s, 0, 0)}, 'leg_r': {'rot': (-0.5 * s, 0, 0)},
                'arm_l': {'rot': (-0.45 * s, 0, 0)}, 'arm_r': {'rot': (0.45 * s, 0, 0)}}

    def work(t):  # zwei Saegezuege je Zyklus, Saege vorn (Treffer = vorderster Punkt bei Frame 1 und 13)
        c = math.cos(TAU * 2 * t)
        return {'body': {'rot': (0.22, 0, 0.05 * c), 'loc': (0, 0, -0.03)},
                'head': {'rot': (0.25, 0, 0)},
                'leg_l': {'rot': (0.2, 0, 0)}, 'leg_r': {'rot': (-0.15, 0, 0)},
                'arm_r': {'rot': (0.95 + 0.35 * c, 0, 0.3)},
                'arm_l': {'rot': (0.6, 0, -0.25)}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    tip = KK.empty('tool', SAW_TIP['p'], arm, 'arm_r')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=tip, tip_name='tool', hit=('work', 1), trunk_r=0.3,
                actions={
                    'idle': dict(loop=True, info='Steht locker in A-Pose, schaut sich um, Arme pendeln leicht.'),
                    'walk': dict(loop=True, speed_mps=1.5, info='Normaler Gang (zwei Schritte) auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[1, 13],
                                 info='Vorgebeugt, saegt mit der Handsaege rechts zweimal pro Zyklus (Stamm +Y).'),
                },
                equipment='Gelber Bauhelm, gruene Latzhose ueber weissem T-Shirt, braune Arbeitshandschuhe, '
                          'Handsaege (oranger Griff) in der rechten Hand.',
                scale_note='Toy-Proportionen (grosser Kopf), 1,75 m mit Helm wie die Quaternius-Arbeiter.',
                description='Praktikant (Forst), Punktaugen, Blick +Y.')


SAW_TIP = {'p': (0, 0, 0)}


def saw(mb, hp):
    """Handsaege: oranger Griff in der Faust, Blatt zeigt nach unten/vorn, Zaehne vorn."""
    hp = Vector(hp)
    down = Vector((0.3, 0.06, -1.0)).normalized()
    M = K.frame_matrix(hp, down, x_hint=(0, 1, 0))
    boxm(mb, M, (0.035, 0.11, 0.075), ORANGE, 3, bevel=0.3, offset=(0, 0.01, 0))
    boxm(mb, M, (0.03, 0.03, 0.09), ORANGE, 2, bevel=0.0, offset=(0, 0.05, 0.03))
    ln = 0.34
    # Blatt (Trapez ueber zwei Boxen), Ruecken hinten, Zahnkante vorn (+lokal Z)
    boxm(mb, M, (0.008, ln * 0.55, 0.085), 'chrome', 3, offset=(0, 0.06 + ln * 0.275, 0.0))
    boxm(mb, M, (0.008, ln * 0.45, 0.06), 'chrome', 3, offset=(0, 0.06 + ln * 0.775, 0.012))
    for k in range(8):
        y = 0.08 + k * ln / 8.3
        zz = 0.042 - 0.016 * (k / 7.0)
        R = M @ Matrix.Translation((0, y, zz)) @ Matrix.Rotation(math.radians(45), 4, 'X')
        boxm(mb, R, (0.007, 0.022, 0.022), 'steel', 3)
    SAW_TIP['p'] = tuple(M @ Vector((0, 0.06 + ln * 0.6, 0.05)))


# ------------------------------------------------------------------ B3) Biber (aufrecht, nach Referenz)

FUR, FUR_L, PAW, TAIL = 'wood', 'wood_light', 'soil_dark', 'wood_dark'


def fur(n):
    return C(FUR, 4) if n.z > 0.6 else C(FUR, 3 if n.z > -0.5 else 2)


def belly(n):
    return C(FUR_L, 3) if n.y > 0.5 else fur(n)


def paddle(mb, c, rx, ry, rz):
    """Flache Kelle mit Rautenmuster (dunkle Rillen auf der Oberseite)."""
    c = Vector(c)
    n_out = 14
    ring = [Vector((rx * math.sin(TAU * i / n_out), ry * math.cos(TAU * i / n_out), 0)) for i in range(n_out)]
    ring = [Vector((p.x * (0.8 + 0.2 * (p.y / ry + 1) / 2), p.y, 0)) for p in ring]  # Blattform, hinten breiter
    top = [mb.vert(c + p + Vector((0, 0, rz))) for p in ring]
    bot = [mb.vert(c + p - Vector((0, 0, rz))) for p in ring]
    ct, cb = mb.vert(c + Vector((0, 0, rz))), mb.vert(c - Vector((0, 0, rz)))
    for i in range(n_out):
        j = (i + 1) % n_out
        mb.face([top[i], top[j], ct], C(TAIL, 3), False, inside=c)
        mb.face([bot[j], bot[i], cb], C(TAIL, 1), False, inside=c)
        mb.face([top[j], top[i], bot[i], bot[j]], C(TAIL, 2), False, inside=c)
    for sgn in (-1, 1):
        d = Vector((sgn * rx, ry, 0)).normalized()
        nrm = Vector((-d.y, d.x, 0))
        for k in (-2, -1, 0, 1, 2):
            q = nrm * (k * 0.05)
            a = (d.x / rx) ** 2 + (d.y / ry) ** 2
            b = 2 * ((q.x * d.x) / rx ** 2 + (q.y * d.y) / ry ** 2)
            cc = (q.x / rx) ** 2 + (q.y / ry) ** 2 - 0.75
            disc = b * b - 4 * a * cc
            if disc <= 0:
                continue
            t0, t1 = (-b - math.sqrt(disc)) / (2 * a), (-b + math.sqrt(disc)) / (2 * a)
            mid = c + q + d * ((t0 + t1) / 2) + Vector((0, 0, rz + 0.001))
            M = K.frame_matrix(mid, d, x_hint=(0, 0, 1))
            boxm(mb, M, (0.006, t1 - t0, 0.004), TAIL, 1)


def build_beaver():
    rig = Rig('beaver')
    body, head, tail = K.MB(), K.MB(), K.MB()
    arms, legs = {}, {}
    ell(body, (0, 0, 0.2), (0.185, 0.165, 0.19), belly, sub=2)
    ell(body, (0, 0.005, 0.36), (0.155, 0.135, 0.15), belly, sub=1)
    hivis(body, (0, 0.0, 0.225), (0, 0.0, 0.39), [0.189, 0.18, 0.166], sides=10, stripes=(0.42,), sw=0.16)
    hc = Vector((0, 0.025, 0.535))
    ell(head, hc, (0.155, 0.14, 0.14), fur, sub=1)
    ell(head, (0, 0.03, 0.46), (0.12, 0.11, 0.06), fur, sub=1)                           # Backen
    ell(head, (0, 0.125, 0.485), (0.08, 0.065, 0.064), lambda n: C(FUR_L, 3 if n.z > -0.3 else 2), sub=1)
    ell(head, (0, 0.183, 0.528), (0.034, 0.02, 0.024), 'black', sub=1)                  # Nase
    for s in (-1, 1):
        box(head, (s * 0.017, 0.185, 0.418), (0.031, 0.018, 0.064), ORANGE, 4, bevel=0.2)  # Nagezaehne
        ell(head, (s * 0.064, 0.137, 0.585), (0.02, 0.012, 0.025), 'black', sub=1)       # Augen
        ell(head, (s * 0.058, 0.148, 0.595), (0.007, 0.004, 0.007), 'white', sub=0)
        ell(head, (s * 0.125, -0.01, 0.635), (0.036, 0.022, 0.036), fur, sub=0)               # Ohren
        # Kapselgehoerschutz (Produkttext P4: Gehoerschutz und Stirnlampe) tief am Kopf
        KK.cyl(head, (s * 0.142, 0.0, 0.53), (s * 0.166, 0.0, 0.53), 0.034, 8, 'coral', base=3)
    hard_hat(head, (0, 0.01, 0.645), 0.132, 0.145, sides=10, brim_front=0.4)
    KK.box(head, (0, 0.135, 0.685), (0.034, 0.016, 0.026), 'asphalt', bevel=0.2)
    KK.cyl(head, (0, 0.141, 0.685), (0, 0.151, 0.685), 0.011, 6, 'light', emit=True)      # Stirnlampe
    ell(tail, (0, -0.16, 0.08), (0.075, 0.08, 0.045), lambda n: C(TAIL, 2), sub=1)
    paddle(tail, (0, -0.36, 0.04), 0.13, 0.2, 0.03)
    piv = Vector((0, -0.17, 0.05))
    N.xf(tail, Matrix.Translation(piv) @ Matrix.Rotation(-0.3, 4, 'X') @ Matrix.Translation(-piv))  # Kelle steigt an
    for s, side in ((-1, 'l'), (1, 'r')):
        a = K.MB()
        tube(a, [(s * 0.15, 0.04, 0.4), (s * 0.18, 0.07, 0.3), (s * 0.18, 0.09, 0.25)], [0.055, 0.048, 0.042], 6,
             FUR, 3)
        ell(a, (s * 0.18, 0.1, 0.235), (0.035, 0.04, 0.03), PAW, sub=1)
        arms[side] = a
        lg = K.MB()
        ell(lg, (s * 0.115, 0.01, 0.12), (0.075, 0.095, 0.1), fur, sub=1)
        box(lg, (s * 0.12, 0.07, 0.022), (0.11, 0.18, 0.044), PAW, bevel=0.35)
        for k in (-1, 0, 1):
            box(lg, (s * 0.12 + k * 0.032, 0.16, 0.014), (0.026, 0.04, 0.028), PAW, 2, bevel=0.3)
        legs[side] = lg
    rig.bone('body', (0, 0, 0.18))
    rig.bone('head', (0, 0.02, 0.45), 'body')
    rig.bone('tail', (0, -0.13, 0.12), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('arm_' + side, (s * 0.15, 0.04, 0.4), 'body')
        rig.bone('leg_' + side, (s * 0.115, 0.0, 0.16), 'body')
        rig.add('arm_' + side, arms[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    rig.add('tail', tail)
    arm, obj = rig.build()

    def idle(t):
        return {'body': {'loc': (0, 0, 0.004 * math.sin(TAU * 2 * t))},
                'head': {'rot': (0.05 * math.sin(TAU * 2 * t), 0, 0.3 * math.sin(TAU * t))},
                'arm_l': {'rot': (0.06 * math.sin(TAU * t), 0, 0)}, 'arm_r': {'rot': (-0.06 * math.sin(TAU * t), 0, 0)},
                'tail': {'rot': (0.12 * pulse(t - 0.6, 12), 0, 0.05 * math.sin(TAU * t))}}

    def walk(t):  # aufrechtes Watscheln, zwei Doppelschritte je Zyklus
        s = math.sin(TAU * 2 * t)
        return {'root': {'loc': (0, 0, 0.012 * abs(math.cos(TAU * 2 * t)))},
                'body': {'rot': (-0.06, 0.09 * s, 0)},
                'arm_l': {'rot': (-0.4 * s, 0, 0)}, 'arm_r': {'rot': (0.4 * s, 0, 0)},
                'leg_l': {'rot': (0.38 * s + 0.06, 0, 0)}, 'leg_r': {'rot': (-0.38 * s + 0.06, 0, 0)},
                'head': {'rot': (0, -0.07 * s, 0.05 * s)},
                'tail': {'rot': (0.05, 0, 0.2 * s)}}

    def work(t):  # vorgebeugt, Pfoten am Stamm, nagt; Biss bei Frame 1, 7, 13, 19
        nib = math.cos(TAU * 4 * t)
        return {'body': {'rot': (-0.3, 0, 0)},
                'leg_l': {'rot': (0.3, 0, 0)}, 'leg_r': {'rot': (0.3, 0, 0)},
                'tail': {'rot': (0.3, 0, 0.08 * math.sin(TAU * t))},
                'arm_l': {'rot': (-1.0, 0, 0.15)}, 'arm_r': {'rot': (-1.0, 0, -0.15)},
                'head': {'loc': (0, 0.03 + 0.012 * nib, 0),
                         'rot': (-0.1 + 0.08 * nib, 0.25 * math.sin(TAU * 2 * t), 0)}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', (0, 0.194, 0.386), arm, 'head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 1), trunk_r=0.35,
                actions={
                    'idle': dict(loop=True, info='Steht aufrecht, schaut sich um, gelegentlicher Kellenzucker.'),
                    'walk': dict(loop=True, speed_mps=0.6,
                                 info='Aufrechtes Watscheln (zwei Doppelschritte) auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[1, 7, 13, 19],
                                 info='Vorgebeugt, Pfoten am Stamm (+Y), nagt mit seitlich gekipptem Kopf.'),
                },
                equipment='Warnweste (offen) mit Reflexstreifen, gelber Helm mit Stirnlampe (emissiv) und '
                          'Kapselgehoerschutz, orange Nagezaehne.',
                scale_note='Cartoon-Biber aufrecht (ca. 0,77 m mit Helm, Kelle liegt hinten am Boden).',
                description='Biber (braun, heller Bauch, Rauten-Kelle) nach Referenzblatt, Blick +Y.')


# ------------------------------------------------------------------ B4) Specht (aufrecht, nach Referenz)

WP_TILT = N.WP_TILT
WP_AXIS, WP_FRONT = N.WP_AXIS, N.WP_FRONT
BLK, CRM = 'navy', 'cream'


def build_woodpecker():
    """Knochen, Drehpunkte, Schnabelspitze und Actions wie neue_stufen.build_woodpecker (Arbeitsziel unveraendert)."""
    rig = Rig('woodpecker')
    body, head, tail, legs, wings = K.MB(), K.MB(), K.MB(), {}, {}
    bc = Vector((0, -0.005, 0.152))
    ell(body, bc, (0.05, 0.05, 0.092), lambda n: C(CRM, 3) if n.y > 0.35 and n.z < 0.6 else C(BLK, 3),
        sub=1, tilt=WP_TILT)
    hivis(body, bc - WP_AXIS * 0.045, bc + WP_AXIS * 0.05, [0.05, 0.057, 0.053], sides=10, stripes=(0.38, 0.72),
          sw=0.13)
    box(body, bc + WP_FRONT * 0.054 + WP_AXIS * 0.0, (0.022, 0.012, 0.09), CRM, 3)        # offene Weste vorn
    ell(body, (0, 0.012, 0.225), (0.03, 0.03, 0.03), lambda n: C(CRM, 3) if n.y > 0.2 else C(BLK, 3), sub=1)  # Hals
    hc = Vector((0, 0.03, 0.262))

    def hcol(n):
        if n.z > 0.25 or n.y < -0.35:
            return C('red', 3)
        return C(CRM, 4)
    ell(head, hc, (0.036, 0.042, 0.04), hcol, sub=2)
    for s in (-1, 1):
        ell(head, (s * 0.03, 0.035, 0.238), (0.007, 0.022, 0.007), 'red', sub=0)            # roter Wangenstreif
        ell(head, (s * 0.028, 0.05, 0.272), (0.011, 0.011, 0.012), 'white', sub=1)
        ell(head, (s * 0.034, 0.053, 0.273), (0.007, 0.008, 0.008), 'black', sub=1)
    # Haube: rote Federspitzen nach hinten oben
    for k, (dy, dz, ln) in enumerate(((-0.02, 0.29, 0.06), (-0.03, 0.27, 0.07), (-0.025, 0.25, 0.055))):
        a = Vector((0, dy, dz))
        b = a + Vector((0, -ln, 0.02 + 0.012 * (1 - k)))
        KK.cyl(head, a, b, 0.016 - 0.002 * k, 5, 'red', r2=0.002, base=3)
    KK.cyl(head, (0, 0.062, 0.262), (0, 0.165, 0.256), 0.014, 6, 'asphalt', base=3, r2=0.0015)  # Schnabel
    hard_hat(head, (0, 0.032, 0.293), 0.036, 0.034, sides=10, brim_front=0.45)
    for s, side in ((-1, 'l'), (1, 'r')):
        w = K.MB()
        ell(w, (s * 0.047, -0.022, 0.158), (0.012, 0.04, 0.082), BLK, sub=1, tilt=WP_TILT)
        for k in range(3):   # helle Winkelbinden
            p = Vector((s * 0.058, -0.03, 0.115)) + WP_AXIS * (0.035 * k) - WP_FRONT * 0.012
            M = K.frame_matrix(p, WP_AXIS, x_hint=(1, 0, 0)) @ Matrix.Rotation(0.6 * s, 4, 'X')
            boxm(w, M, (0.004, 0.01, 0.03), CRM, 4)
        wings[side] = w
        lg = K.MB()
        tube(lg, [(s * 0.025, 0.0, 0.075), (s * 0.028, 0.012, 0.012)], [0.008, 0.007], 5, 'wood_dark', 3)
        for dx, dy in ((-0.012, 0.032), (0.0, 0.036), (0.012, 0.032), (0.0, -0.026)):
            box(lg, (s * 0.028 + dx, 0.012 + dy / 2, 0.005), (0.007, abs(dy), 0.008), 'wood_dark', 3)
        legs[side] = lg
    # Schwanz: gefaecherte Federn schwarz/creme
    for k, (dx, col) in enumerate(((-0.022, BLK), (-0.008, CRM), (0.008, BLK), (0.022, CRM))):
        a = Vector((dx * 0.4, -0.045, 0.09))
        b = Vector((dx * 1.6, -0.125, 0.008 + 0.006 * (k % 2)))
        M = K.frame_matrix((a + b) / 2, b - a, x_hint=(1, 0, 0))
        boxm(tail, M, (0.016, (b - a).length, 0.007), col, 3)
    rig.bone('body', (0, 0, 0.085))
    rig.bone('head', (0, 0.03, 0.225), 'body')
    rig.bone('tail', (0, -0.045, 0.085), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('wing_' + side, (s * 0.05, 0.0, 0.215), 'body')
        rig.bone('leg_' + side, (s * 0.025, 0.0, 0.075), 'root')
        rig.add('wing_' + side, wings[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    rig.add('tail', tail)
    arm, obj = rig.build()

    def idle(t):
        look = 0.45 * math.sin(TAU * t) * (1 if math.sin(TAU * t) > 0 else 0.6)
        return {'body': {'loc': (0, 0, 0.002 * math.sin(TAU * 2 * t))},
                'head': {'rot': (0.05 * math.sin(TAU * 3 * t), 0, look)},
                'tail': {'rot': (0.08 * pulse(t * 2 - 0.3, 10), 0, 0)}}

    def walk(t):  # zwei Huepfer
        air = max(0.0, math.sin(TAU * 2 * t))
        return {'root': {'loc': (0, 0, 0.05 * air)},
                'body': {'rot': (-0.12 * air, 0, 0)},
                'head': {'rot': (0.1 * air, 0, 0)},
                'leg_l': {'rot': (-0.5 * air, 0, 0)}, 'leg_r': {'rot': (-0.5 * air, 0, 0)},
                'wing_l': {'rot': (0, -0.35 * air, 0)}, 'wing_r': {'rot': (0, 0.35 * air, 0)},
                'tail': {'rot': (0.15 * air, 0, 0)}}

    def work(t):  # drei Schlaege: Treffer bei Frame 1, 9, 17
        p = pulse(3 * t, 8)
        back = 1 - p
        return {'body': {'rot': (0.22, 0, 0)},
                'leg_l': {'rot': (0, 0, 0)}, 'leg_r': {'rot': (0, 0, 0)},
                'tail': {'rot': (-0.18, 0, 0)},
                'head': {'loc': (0, 0.03 * p - 0.012 * back, 0), 'rot': (-0.32 + 0.22 * back - 0.08 * p, 0, 0)},
                'wing_l': {'rot': (0, -0.05 * p, 0)}, 'wing_r': {'rot': (0, 0.05 * p, 0)}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', (0, 0.165, 0.256), arm, 'head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 1), trunk_r=0.25,
                actions={
                    'idle': dict(loop=True, info='Steht, schaut sich um, Schwanzzucken.'),
                    'walk': dict(loop=True, speed_mps=0.5, info='Zwei Huepfer auf der Stelle (Ursprung hebt sich).'),
                    'work': dict(loop=True, hit_frames=[1, 9, 17],
                                 info='Aufrecht mit Stuetzschwanz, hackt dreimal pro Zyklus in den Stamm (+Y). '
                                      'Der Spielcode darf das Modell am Stamm hoeher setzen.'),
                },
                equipment='Offene Warnweste mit zwei Reflexstreifen, gelber Bauhelm, rote Haube schaut hinten heraus.',
                scale_note='Leicht ueberzeichnet (ca. 0,34 m hoch, echter Buntspecht ca. 0,25 m).',
                description='Specht (schwarz-creme, roter Kopf und Haube, langer Schnabel) nach Referenzblatt, Blick +Y.')


# ------------------------------------------------------------------ B5) Eichhoernchen (aufrecht, nach Referenz)

SQ_FUR, SQ_L = 'rust', 'cream'


def sq_fur(n):
    return C(SQ_FUR, 4) if n.z > 0.55 else C(SQ_FUR, 3 if n.z > -0.5 else 2)


def build_squirrel():
    rig = Rig('squirrel')
    body, head, tail = K.MB(), K.MB(), K.MB()
    arms, legs = {}, {}
    ell(body, (0, 0, 0.135), (0.066, 0.056, 0.1), lambda n: C(SQ_L, 3) if n.y > 0.55 else sq_fur(n), sub=1)
    # gruene Arbeitsschuerze: Latz, Rock, Tasche, Knoepfe, Traeger, Schleife hinten
    box(body, (0, 0.05, 0.12), (0.118, 0.024, 0.11), GREEN, 3, bevel=0.2)
    box(body, (0, 0.056, 0.192), (0.078, 0.014, 0.05), GREEN, 3)
    box(body, (0, 0.064, 0.115), (0.07, 0.008, 0.04), GREEN_D, 3)
    for s in (-1, 1):
        box(body, (s * 0.03, 0.064, 0.212), (0.012, 0.008, 0.012), 'gold', 3)
        M = K.frame_matrix((s * 0.016, -0.06, 0.1), (s, 0, 0.3), x_hint=(0, 1, 0))
        boxm(body, M, (0.014, 0.03, 0.016), GREEN, 3)                       # Schleife
    hc = Vector((0, 0.012, 0.28))

    def hcol(n):
        if n.y > 0.55 and n.z < 0.0:
            return C(SQ_L, 3)
        return sq_fur(n)
    ell(head, hc, (0.062, 0.056, 0.056), hcol, sub=1)
    ell(head, (0, 0.05, 0.262), (0.034, 0.03, 0.026), lambda n: C(SQ_L, 3), sub=1)
    ell(head, (0, 0.079, 0.272), (0.008, 0.006, 0.006), 'coffee', sub=0)
    for s in (-1, 1):
        ell(head, (s * 0.028, 0.052, 0.292), (0.012, 0.007, 0.016), NAVY, sub=1)
        ell(head, (s * 0.025, 0.058, 0.298), (0.004, 0.002, 0.004), 'white', sub=0)
        KK.cyl(head, (s * 0.036, -0.004, 0.32), (s * 0.05, -0.01, 0.39), 0.024, 4, SQ_FUR, r2=0.003, base=3)
    hard_hat(head, (0, 0.014, 0.318), 0.053, 0.046, sides=10, brim_front=0.42)
    pts = [(0, -0.05, 0.07), (0, -0.12, 0.085), (0, -0.16, 0.18), (0, -0.15, 0.29), (0, -0.11, 0.36), (0, -0.06, 0.37)]
    rad = [0.03, 0.055, 0.072, 0.072, 0.055, 0.025]
    K.add_tube(tail, [Vector(p) for p in pts], rad, 8, lambda k, i: C(SQ_FUR, 4 if i in (1, 2) else 3),
               cap_cell=C(SQ_FUR, 4), cap_start_cell=C(SQ_FUR, 3), smooth=False)
    for s, side in ((-1, 'l'), (1, 'r')):
        a = K.MB()
        tube(a, [(s * 0.058, 0.015, 0.2), (s * 0.06, 0.04, 0.15), (s * 0.045, 0.07, 0.135)], [0.019, 0.016, 0.014],
             6, SQ_FUR, 3)
        ell(a, (s * 0.04, 0.078, 0.135), (0.014, 0.014, 0.013), SQ_FUR, sub=0)
        if side == 'l':  # Brett im linken Arm
            M = K.frame_matrix((-0.045, 0.086, 0.155), (0.15, 0.12, 1.0), x_hint=(1, 0, 0))
            boxm(a, M, (0.034, 0.13, 0.018), 'wood', 3)
            boxm(a, M, (0.036, 0.004, 0.02), 'wood_dark', 3, offset=(0, 0.03, 0))
        arms[side] = a
        lg = K.MB()
        ell(lg, (s * 0.045, -0.005, 0.06), (0.036, 0.052, 0.055), sq_fur, sub=1)
        box(lg, (s * 0.046, 0.03, 0.012), (0.04, 0.085, 0.024), SQ_FUR, 2, bevel=0.35)
        legs[side] = lg
    rig.bone('body', (0, 0, 0.06))
    rig.bone('head', (0, 0.01, 0.23), 'body')
    rig.bone('tail', (0, -0.05, 0.08), 'body')
    for s, side in ((-1, 'l'), (1, 'r')):
        rig.bone('arm_' + side, (s * 0.058, 0.015, 0.2), 'body')
        rig.bone('leg_' + side, (s * 0.045, -0.005, 0.07), 'body')
        rig.add('arm_' + side, arms[side])
        rig.add('leg_' + side, legs[side])
    rig.add('body', body)
    rig.add('head', head)
    rig.add('tail', tail)
    arm, obj = rig.build()

    def idle(t):
        return {'body': {'loc': (0, 0, 0.002 * math.sin(TAU * 2 * t))},
                'head': {'rot': (0.08 * math.sin(TAU * 4 * t) * pulse(t - 0.25, 4), 0, 0.35 * math.sin(TAU * t))},
                'tail': {'rot': (0.1 * math.sin(TAU * t), 0, 0.12 * math.sin(TAU * 2 * t))}}

    def walk(t):  # zwei Huepfer aufrecht
        s = math.sin(TAU * 2 * t)
        air = max(0.0, s)
        return {'root': {'loc': (0, 0, 0.035 * air)},
                'body': {'rot': (-0.15 - 0.08 * s, 0, 0)},
                'head': {'rot': (0.1 * s, 0, 0)},
                'leg_l': {'rot': (0.15 + 0.45 * s, 0, 0)}, 'leg_r': {'rot': (0.15 + 0.4 * s, 0, 0)},
                'arm_r': {'rot': (-0.3 * s, 0, 0)},
                'tail': {'rot': (0.2 * s, 0, 0)}}

    def work(t):  # vorgebeugt, rechte Pfote am Stamm, nagt in schnellen Bissen; Biss bei Frame 1, 7, 13, 19
        nib = math.cos(TAU * 4 * t)
        return {'body': {'rot': (-0.1, 0, 0)},
                'leg_l': {'rot': (0.1, 0, 0)}, 'leg_r': {'rot': (0.1, 0, 0)},
                'arm_r': {'rot': (-0.7, 0, -0.1)}, 'arm_l': {'rot': (-0.15, 0, 0)},
                'tail': {'rot': (0.15 + 0.05 * math.sin(TAU * t), 0, 0)},
                'head': {'loc': (0, 0.006 * nib, 0), 'rot': (-0.15 + 0.1 * nib, 0, 0.12 * math.sin(TAU * 2 * t))}}

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', (0, 0.07, 0.245), arm, 'head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 1), trunk_r=0.25,
                actions={
                    'idle': dict(loop=True, info='Steht aufrecht, Schwanz wippt, Kopf zuckt.'),
                    'walk': dict(loop=True, speed_mps=1.2, info='Zwei aufrechte Huepfer auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[1, 7, 13, 19],
                                 info='Leicht vorgebeugt, rechte Pfote am Stamm (+Y), nagt in schnellen Bissen.'),
                },
                equipment='Gruene Arbeitsschuerze mit Tasche und Messingknoepfen, gelber Bauhelm (Ohren ragen heraus), '
                          'kleines Brett im linken Arm.',
                scale_note='Cartoon-Eichhoernchen aufrecht (0,4 m mit Helm, Schwanz bis 0,37 m).',
                description='Eichhoernchen (rotorange, heller Bauch, buschiger Schwanz) nach Referenzblatt, Blick +Y.')


# ------------------------------------------------------------------ B2) Termiten-Trupp (nach Referenz)

TERMITES, T_LEGS, T_PHASE, T_CHIP = N.TERMITES, N.T_LEGS, N.T_PHASE, N.T_CHIP


def seg_tube(mb, pts, radii, sides, cols):
    """Rohr mit Farbe je Abschnitt (cols zyklisch), z. B. gegliederte Fuehler/Beine."""
    K.add_tube(mb, [Vector(p) for p in pts], radii, sides, lambda k, i: C(*cols[i % len(cols)]),
               cap_cell=C(*cols[-1]))


def termite_parts(i):
    """Arbeiter-Termite nach Referenz: cremefarben, gegliederter Hinterleib, grosse braune Mandibeln, dunkle
    Augen, gegliederte Fuehler, Warnweste mit Reflexstreifen und navy Saum, gelber Helm; Vorderbeine erhoben."""
    body, head = K.MB(), K.MB()
    legs = {}
    cy, ry, rx, rz = -0.082, 0.07, 0.042, 0.037
    ell(body, (0, cy, 0.05), (rx, ry, rz), 'debarked', sub=1)
    for y in (-0.055, -0.085, -0.115):
        f = math.sqrt(max(0.0, 1 - ((y - cy) / ry) ** 2))
        tube(body, [(0, y, 0.05), (0, y - 0.005, 0.05)], [rx * f * 1.03, rx * f * 1.03], 6, 'chips', 3, cap=False)
    ell(body, (0, 0.0, 0.05), (0.024, 0.032, 0.024), 'debarked', sub=0)                          # Brust
    hivis(body, (0, -0.02, 0.05), (0, 0.022, 0.052), [0.029, 0.028], sides=6, stripes=(0.5,), sw=0.25)
    for y in (-0.021, 0.022):
        tube(body, [(0, y - 0.002, 0.05), (0, y + 0.002, 0.051)], [0.0305, 0.0305], 6, NAVY, 3, cap=False)
    ell(head, (0, 0.058, 0.06), (0.032, 0.032, 0.03), 'debarked_end', sub=1)
    for s in (-1, 1):
        box(head, (s * 0.028, 0.066, 0.064), (0.014, 0.018, 0.02), NAVY)                        # Augen
        seg_tube(head, [(s * 0.012, 0.08, 0.05), (s * 0.02, 0.1, 0.045), (s * 0.016, 0.117, 0.04),
                        (s * 0.004, 0.128, 0.038)], [0.009, 0.0075, 0.005, 0.002], 3,
                 [('wood', 2), ('wood', 3), ('wood', 2)])                                         # Mandibeln
        pts = [(s * 0.012, 0.07, 0.08), (s * 0.026, 0.083, 0.11), (s * 0.04, 0.104, 0.132), (s * 0.054, 0.132, 0.137)]
        seg_tube(head, pts, [0.0038] * 4, 3, [('wood', 3), ('wood', 4)])                         # Fuehler
    hard_hat(head, (0, 0.056, 0.079), 0.03, 0.026, sides=7, brim_front=0.45, lite=True)
    if i in T_CHIP:
        M = Matrix.Translation((0.004, 0.126, 0.042)) @ Matrix.Rotation(0.5, 4, 'Z')
        KK.box_m(head, M, (0.045, 0.014, 0.008), 'wood_light', 5, bevel=0.0)
    for j, (y, dy) in enumerate(T_LEGS):
        for side, s in (('l', -1), ('r', 1)):
            m = K.MB()
            if j == 0:   # Vorderbeine erhoben (Referenz)
                pts = [(s * 0.016, y, 0.044), (s * 0.042, y + 0.012, 0.072), (s * 0.05, y + 0.04, 0.062)]
            else:
                pts = [(s * 0.016, y, 0.044), (s * 0.04, y + dy, 0.064), (s * 0.054, y + dy * 1.6, 0.002)]
            seg_tube(m, pts, [0.0055, 0.0048, 0.0036], 3, [('debarked',), ('wood', 3)])
            legs['leg%d%s' % (j, side)] = m
    return body, head, legs


def build_termite():
    """Knochen, Formation, Actions und Mund wie neue_stufen.build_termite (Arbeitsziel unveraendert)."""
    rig = Rig('termite')
    for i, (px, py, yaw, _foreman) in enumerate(TERMITES):
        M = Matrix.Translation((px, py, 0)) @ Matrix.Rotation(yaw, 4, 'Z')
        fwd = M.to_3x3() @ Vector((0, 1, 0))
        body, head, legs = termite_parts(i)
        p = 't%d_' % i
        rig.bone(p + 'body', M @ Vector((0, 0.0, 0.05)), 'root', fwd, 0.03)
        rig.bone(p + 'head', M @ Vector((0, 0.03, 0.055)), p + 'body', fwd, 0.03)
        rig.add(p + 'body', N.xf(body, M))
        rig.add(p + 'head', N.xf(head, M))
        for ln, m in legs.items():
            j, side = int(ln[3]), ln[4]
            s = -1 if side == 'l' else 1
            rig.bone(p + ln, M @ Vector((s * 0.016, T_LEGS[j][0], 0.044)), p + 'body', fwd, 0.02)
            rig.add(p + ln, N.xf(m, M))
    arm, obj = rig.build()

    def idle(t):
        pose = {}
        for i in range(len(TERMITES)):
            ph = T_PHASE[i]
            p = 't%d_' % i
            pose[p + 'body'] = {'loc': (0, 0, 0.0015 * math.sin(TAU * (t + ph)))}
            pose[p + 'head'] = {'rot': (0.06 * math.sin(TAU * 2 * (t + ph)), 0, 0.28 * math.sin(TAU * (t + ph)))}
            for side, s in (('l', -1), ('r', 1)):   # erhobene Vorderbeine winken leicht
                pose[p + 'leg0' + side] = {'rot': (0.15 * math.sin(TAU * 2 * (t + ph)), 0, 0)}
        return pose

    def walk(t):
        pose = {}
        for i in range(len(TERMITES)):
            p = 't%d_' % i
            ph = T_PHASE[i] * 0.2
            pose[p + 'body'] = {'loc': (0, 0, 0.003 * abs(math.sin(TAU * 2 * (t + ph)))),
                                'rot': (0, 0.05 * math.sin(TAU * 2 * (t + ph)), 0)}
            pose[p + 'head'] = {'rot': (0, 0, 0.08 * math.sin(TAU * 2 * (t + ph)))}
            for j in range(3):
                for side, s in (('l', -1), ('r', 1)):
                    setA = (j + (0 if side == 'l' else 1)) % 2 == 0
                    th = TAU * 2 * (t + ph) + (0 if setA else math.pi)
                    lift = 0.3 * max(0.0, math.cos(th))
                    pose[p + 'leg%d%s' % (j, side)] = {'rot': (0, -s * lift, -s * 0.38 * math.sin(th))}
        return pose

    def work(t):
        pose = {}
        for i in range(len(TERMITES)):
            p = 't%d_' % i
            ph = T_PHASE[i]
            chew = max(0.0, math.sin(TAU * 2 * (t + (0 if i == 0 else ph))))
            pose[p + 'body'] = {'loc': (0, 0.008 * chew, -0.002 * chew), 'rot': (-0.08 * chew, 0, 0)}
            pose[p + 'head'] = {'rot': (-0.32 * chew, 0, 0.1 * math.sin(TAU * 4 * (t + ph)))}
            for j in range(3):
                for side, s in (('l', -1), ('r', 1)):
                    pose[p + 'leg%d%s' % (j, side)] = {'rot': (0, 0, -s * 0.06 * chew)}
        return pose

    acts = [loop_act(arm, 'idle', 48, idle), loop_act(arm, 'walk', 24, walk), loop_act(arm, 'work', 24, work)]
    M0 = Matrix.Translation(TERMITES[0][:2] + (0,))
    KK.rest_pose(arm)
    mouth = KK.empty('mouth', M0 @ Vector((0, 0.128, 0.044)), arm, 't0_head')
    return dict(arm=arm, mesh=obj, acts=acts, mouth=mouth, hit=('work', 4), trunk_r=0.3,
                actions={
                    'idle': dict(loop=True, info='Trupp steht, Koepfe schauen sich versetzt um, Vorderbeine winken.'),
                    'walk': dict(loop=True, speed_mps=0.4, info='Dreifuss-Gang aller fuenf Termiten auf der Stelle.'),
                    'work': dict(loop=True, hit_frames=[4, 16],
                                 info='Alle nagen versetzt am Stamm vor dem Trupp (Vorarbeiter t0: Biss bei 4 und 16).'),
                },
                equipment='Jede Termite mit Warnweste (Reflexstreifen, navy Saum) und gelbem Bauhelm; t2 und t4 '
                          'tragen einen Holzspan im Maul.',
                scale_note='Stark ueberzeichnet (je Termite ca. 0,27 m statt 1 cm), damit der Trupp im Spiel lesbar ist.',
                description='Termiten-Trupp: fuenf Termiten in Keilformation nach Referenzblatt, Blick +Y.')


# ------------------------------------------------------------------ Lauf

BUILDERS = {
    'worker_intern': ('crew', 'build_worker_intern', 3000),
    'beaver': ('animals', 'build_beaver', 3000),
    'woodpecker': ('animals', 'build_woodpecker', 2000),
    'squirrel': ('animals', 'build_squirrel', 2000),
    'termite': ('animals', 'build_termite', 3000),
}


def run(ids):
    KK.use_big_palette()
    out = {}
    for aid in ids:
        folder, fn, budget = BUILDERS[aid]
        KK.clear_scene()
        h = globals()[fn]()
        arm, obj, acts = h['arm'], h['mesh'], h['acts']
        KK.stash_actions(arm, acts)
        N.pose_at(arm, bpy.data.actions[h['hit'][0]], h['hit'][1])
        dg = bpy.context.evaluated_depsgraph_get()
        dg.update()
        target = h['mouth'].evaluated_get(dg).matrix_world.translation.copy()
        KK.rest_pose(arm)
        wt = KK.empty('work_target', target, arm, 'root')
        tris = N.tris_of([obj])
        mn, mx = N.bounds([obj])
        out_dir = os.environ.get('FIG_OUT') or os.path.join(ROOT, 'assets', 'models', folder)
        os.makedirs(out_dir, exist_ok=True)
        path = os.path.join(out_dir, aid + '.glb')
        KK.export([arm, obj, h['mouth'], wt], path, animations=True)
        js = N.glb_json(path)
        acts_doc = {}
        for a in acts:
            f0, f1 = int(a.frame_range[0]), int(a.frame_range[1])
            d = {'frames': [f0, f1], 'seconds': round((f1 - f0) / N.FPS, 3)}
            d.update(h['actions'][a.name])
            acts_doc[a.name] = d
        tip = h.get('tip_name', 'mouth')
        model = {
            'file': aid + '.glb', 'tris': tris, 'budget': budget, 'ok': tris <= budget,
            'size_xyz': [round(mx[i] - mn[i], 3) for i in range(3)], 'min_xyz': N.vec(mn), 'max_xyz': N.vec(mx),
            'origin': 'Boden, Mitte unter der Figur (bzw. dem Trupp)', 'description': h['description'],
            'scale_note': h['scale_note'], 'equipment': h['equipment'],
            'reference': 'docs/art/ref/%s/sheet.png' % aid,
            'armature': arm.name, 'mesh': obj.name, 'bones': [b.name for b in arm.data.bones],
            'skinning': 'starr: jeder Vertex haengt zu 100 % an genau einem Knochen',
            'empties': {
                tip: {'bone': h['mouth'].parent_bone, 'pos': N.vec(h['mouth'].matrix_world.translation),
                      'info': 'Maul/Schnabelspitze bzw. Werkzeug (folgt der Animation): Spaene-Partikel'},
                'work_target': {'bone': 'root', 'pos': N.vec(target),
                                'info': 'Stammoberflaeche bei work (%s beim ersten Treffer); Stammachse liegt um '
                                        'den Stammradius weiter in +Y' % tip},
            },
            'actions': acts_doc,
            'glb': {'animations': [a.get('name') for a in js.get('animations', [])],
                    'nodes': [n.get('name') for n in js.get('nodes', [])],
                    'materials': [m.get('name') for m in js.get('materials', [])],
                    'images_embedded': bool(js.get('images'))},
        }
        header = {'generated_by': GEN, 'license': 'CC0',
                  'coordinates': 'Blender-Koordinaten (Z oben, Blick +Y, rechts +X); in Godot: (x, z, -y).',
                  'fps': N.FPS, 'root_motion': False, 'palette': 'build_palette (256x256, eingebettet)'}
        if not os.environ.get('FIG_OUT'):
            N.write_manifest(folder, {aid: model}, header)
        out[aid] = dict(tris=tris, size=model['size_xyz'], min=N.vec(mn), max=N.vec(mx), target=N.vec(target),
                        bones=model['bones'], anims=model['glb']['animations'])
        print('FIGUR', aid, json.dumps(out[aid]))
    return out


if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    run(argv[0].split(',') if argv else list(BUILDERS))
