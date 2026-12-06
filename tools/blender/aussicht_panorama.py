"""360-Grad-Regenwald-Kulisse fuer die Fensteraussicht der Basis (Doku in docs/PLAN.md, Aenderungslog 2026-12-06).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/aussicht_panorama.py -- [--res 4096] [--samples 32]
        [--moods morgen,gewitter,abend] [--out assets/textures/aussicht]
Baut einmal die Szene (Flusstal mit Mäander, unberuehrter Low-Poly-Urwald, Tafelberge und ein Bergring, Nebel) und
rendert sie je Stimmung als Equirect-Panorama (Cycles, Panorama-Kamera) nach <out>/aussicht_<stimmung>.jpg.
Orientierung: Bildmitte = Blender +Y (Godot -Z), rechts davon +X. Alles prozedural (numpy), keine fremden Assets;
die Renders sind CC0. Der Nebel steckt im Material (Abstand und Hoehe zur Kamera), nicht in einem Volumen.
"""

import math
import os
import sys
import time

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []


def arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


RES_W = int(arg('--res', '4096'))
SAMPLES = int(arg('--samples', '32'))
MOODS = arg('--moods', 'morgen,gewitter,abend').split(',')
OUT = os.path.abspath(arg('--out', os.path.join(ROOT, 'assets', 'textures', 'aussicht')))
SEED = 20261206
EXTENT = 6400.0
CELLS = 640
TREES = 230000
FOREST_R = 3000.0
RIVER_Z = 2.0

# Stimmungen: Sonne (Hoehe/Richtung in Grad, Staerke, Farbe), Himmel (Horizont, Zenit), Nebel (Sonnenseite, Gegenseite,
# Dichte je m, Talnebel-Hoehe), Wolken (Deckung 0-1, Licht, Schatten), Gruen-Tonung, Wasserfarbe.
MOOD = {
    'morgen': dict(
        sun_el=13.0, sun_az=35.0, sun_str=8.0, sun_col=(1.0, 0.72, 0.42),
        hor=(1.0, 0.72, 0.38), zen=(0.18, 0.4, 0.78), fog_a=(1.0, 0.72, 0.42), fog_b=(0.5, 0.62, 0.8),
        fog_k=0.00015, valley_h=95.0, cloud=0.8, cloud_lit=(1.0, 0.62, 0.3), cloud_dark=(0.28, 0.24, 0.34),
        ambient=0.55, disc=1.0, tint=(1.0, 1.0, 0.95), water=(0.95, 0.65, 0.35)),
    'gewitter': dict(
        sun_el=40.0, sun_az=120.0, sun_str=0.9, sun_col=(0.8, 0.85, 0.9),
        hor=(0.46, 0.52, 0.52), zen=(0.1, 0.12, 0.17), fog_a=(0.42, 0.48, 0.5), fog_b=(0.3, 0.35, 0.38),
        fog_k=0.0006, valley_h=110.0, cloud=0.97, cloud_lit=(0.62, 0.66, 0.68), cloud_dark=(0.06, 0.07, 0.1),
        ambient=0.7, disc=0.0, tint=(0.85, 0.95, 0.95), water=(0.3, 0.38, 0.4)),
    'abend': dict(
        sun_el=3.5, sun_az=235.0, sun_str=6.0, sun_col=(1.0, 0.42, 0.15),
        hor=(1.0, 0.38, 0.14), zen=(0.1, 0.1, 0.32), fog_a=(1.0, 0.45, 0.22), fog_b=(0.38, 0.28, 0.5),
        fog_k=0.00017, valley_h=100.0, cloud=0.7, cloud_lit=(1.0, 0.36, 0.18), cloud_dark=(0.14, 0.09, 0.22),
        ambient=0.4, disc=1.0, tint=(1.0, 0.92, 0.85), water=(1.0, 0.4, 0.2)),
}


# ---------------------------------------------------------------- Rauschen / Gelaende (numpy)
def _hash(ix, iy, s):
    v = np.sin(ix * 127.1 + iy * 311.7 + s * 74.7) * 43758.5453
    return v - np.floor(v)


def vnoise(x, y, s=0):
    xi, yi = np.floor(x), np.floor(y)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _hash(xi, yi, s), _hash(xi + 1, yi, s)
    c, d = _hash(xi, yi + 1, s), _hash(xi + 1, yi + 1, s)
    return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy


def fbm(x, y, oct_=4, s=0):
    t, amp, f, norm = 0.0, 1.0, 1.0, 0.0
    for i in range(oct_):
        t = t + vnoise(x * f, y * f, s + i * 17) * amp
        norm += amp
        amp *= 0.5
        f *= 2.0
    return t / norm


def river_dist(x, y):
    """Abstand zu zwei Fluessen (Maeander); Fluss A im Norden, Fluss B im Westen/Suedosten."""
    # A: y = f(x), Naeherung des Abstands ueber die senkrechte Distanz mal Kosinus der Steigung.
    ya = 520 + 240 * np.sin(x / 430.0) + 90 * np.sin(x / 170.0 + 1.3) - 0.00011 * x * x
    sa = 240 / 430.0 * np.cos(x / 430.0) + 90 / 170.0 * np.cos(x / 170.0 + 1.3) - 0.00022 * x
    da = np.abs(y - ya) / np.sqrt(1 + sa * sa)
    xb = -820 + 260 * np.sin(y / 380.0 + 0.7) + 80 * np.sin(y / 150.0)
    sb = 260 / 380.0 * np.cos(y / 380.0 + 0.7) + 80 / 150.0 * np.cos(y / 150.0)
    db = np.abs(x - xb) / np.sqrt(1 + sb * sb)
    # Fluss C: schmaler Zufluss im Suedosten
    yc = -900 + 0.5 * (x - 300) + 160 * np.sin(x / 300.0)
    dc = np.abs(y - yc) / np.sqrt(1 + 0.3)
    width = 70 + 40 * np.sin(x / 600.0) ** 2
    return np.minimum(np.minimum(da / (width / 70.0), db / 1.1), dc / 0.7)


TEPUIS = [(-1650, 1750, 260, 300), (1900, 1500, 320, 360), (350, 2500, 300, 330), (-2300, -250, 280, 280),
          (2300, -700, 240, 250), (-300, -2300, 330, 340), (-1700, -1800, 260, 300), (1200, -2200, 220, 230)]


def height(x, y):
    """Boden (ohne Wasser). Kamerahuegel in der Mitte, Flusstal, Tafelberge, Bergring."""
    r = np.sqrt(x * x + y * y)
    base = 35 + 80 * fbm(x / 520.0, y / 520.0, 4, 3) + 280 * np.maximum(0, fbm(x / 1100.0, y / 1100.0, 3, 9) - 0.42) * np.clip((np.sqrt(x * x + y * y) - 350.0) / 600.0, 0, 1)
    base += 16 * (vnoise(x / 60.0, y / 60.0, 5) - 0.5)
    # Huegel unter der Kamera
    hill = 80 * np.exp(-(r / 260.0) ** 2)
    base = base + hill
    # Fluss: Taleinschnitt
    d = river_dist(x, y)
    valley = np.clip(d / 340.0, 0, 1)
    valley = valley * valley * (3 - 2 * valley)
    bank = 4 + 120 * valley + 0 * d
    bed = np.minimum(base, RIVER_Z - 3.0 + bank * 0.4)
    h = bed * (1 - valley) + base * valley
    h = np.where(d < 110, RIVER_Z - 3.0 + (d / 110.0) ** 2 * 5.0, h)
    # Tafelberge
    for (cx, cy, rad, hgt) in TEPUIS:
        cx, cy, hgt = cx * 0.7, cy * 0.7, hgt * 1.5
        dd = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) * (1 + 0.8 * (fbm(x / 180.0, y / 180.0, 3, 2) - 0.5))
        wall = np.clip((rad * 1.9 - dd) / (rad * 0.9), 0, 1)
        wall = wall * wall * (3 - 2 * wall)
        top = np.clip((rad - dd) / 25.0, 0, 1)
        h = h + wall * hgt * (0.3 + 0.7 * top) * (0.9 + 0.2 * vnoise(x / 70.0, y / 70.0, 8))
    # Bergring weit draussen
    ring = np.clip((r - 1350.0) / 1100.0, 0, 1)
    ridge = 1.0 - np.abs(2.0 * fbm(x / 700.0, y / 700.0, 4, 21) - 1.0)
    h = h + ring * ring * (380 + 640 * ridge)
    return h


CAM = np.array([0.0, 0.0, float(height(np.array(0.0), np.array(0.0))) + 75.0])


# ---------------------------------------------------------------- Mesh-Helfer
def mesh_from_tris(name, verts, faces, colors, material):
    me = bpy.data.meshes.new(name)
    n = len(verts)
    me.vertices.add(n)
    me.vertices.foreach_set('co', np.ascontiguousarray(verts, dtype=np.float32).ravel())
    f = len(faces)
    me.loops.add(f * 3)
    me.loops.foreach_set('vertex_index', np.ascontiguousarray(faces, dtype=np.int32).ravel())
    me.polygons.add(f)
    me.polygons.foreach_set('loop_start', np.arange(f, dtype=np.int32) * 3)
    me.polygons.foreach_set('loop_total', np.full(f, 3, dtype=np.int32))
    me.update()
    ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
    rgba = np.concatenate([colors, np.ones((n, 1))], axis=1).astype(np.float32)
    ca.data.foreach_set('color', rgba.ravel())
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def icosphere_template(sub):
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    v = np.array([tuple(x.co) for x in bm.verts], dtype=np.float32)
    idx = {x: i for i, x in enumerate(bm.verts)}
    f = np.array([[idx[x] for x in face.verts] for face in bm.faces], dtype=np.int32)
    bm.free()
    return v, f


def cone_template(sides):
    """Stamm: offener Kegelstumpf (unten Radius 1, oben 0.6), Hoehe 1."""
    ang = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    bot = np.stack([np.cos(ang), np.sin(ang), np.zeros(sides)], 1)
    top = np.stack([0.6 * np.cos(ang), 0.6 * np.sin(ang), np.ones(sides)], 1)
    v = np.concatenate([bot, top]).astype(np.float32)
    f = []
    for i in range(sides):
        j = (i + 1) % sides
        f.append([i, j, sides + j])
        f.append([i, sides + j, sides + i])
    return v, np.array(f, dtype=np.int32)


def instances(tmpl, pos, scale_xyz, yaw, col):
    """Verteilt ein Template (V,3 / F,3) auf N Instanzen. pos (N,3), scale (N,3), yaw (N), col (N,3)."""
    tv, tf = tmpl
    n, v = len(pos), len(tv)
    c, s = np.cos(yaw), np.sin(yaw)
    x = tv[None, :, 0] * scale_xyz[:, 0:1]
    y = tv[None, :, 1] * scale_xyz[:, 1:2]
    z = tv[None, :, 2] * scale_xyz[:, 2:3]
    rx = x * c[:, None] - y * s[:, None]
    ry = x * s[:, None] + y * c[:, None]
    verts = np.stack([rx + pos[:, 0:1], ry + pos[:, 1:2], z + pos[:, 2:3]], axis=2).reshape(-1, 3)
    faces = (tf[None, :, :] + (np.arange(n) * v)[:, None, None]).reshape(-1, 3)
    colors = np.repeat(col, v, axis=0)
    return verts, faces, colors


# ---------------------------------------------------------------- Materialien
def make_material(name, kind, mood):
    """kind: 'land' (Vertexfarbe), 'water'. Nebel = Mix zur Nebelfarbe nach Abstand/Hoehe/Richtung."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    N = nt.nodes.new
    L = nt.links.new

    out = N('ShaderNodeOutputMaterial')
    if kind == 'land':
        col = N('ShaderNodeAttribute')
        col.attribute_name = 'Col'
        base = N('ShaderNodeBsdfDiffuse')
        tn = N('ShaderNodeMix')
        tn.data_type = 'RGBA'
        tn.blend_type = 'MULTIPLY'
        tn.name = 'tint'
        tn.inputs[0].default_value = 1.0
        L(col.outputs['Color'], tn.inputs[6])
        L(tn.outputs[2], base.inputs['Color'])
    else:
        base = N('ShaderNodeBsdfGlossy')
        base.inputs['Roughness'].default_value = 0.04
        base.inputs['Color'].default_value = (0.5, 0.42, 0.3, 1)
        base.name = 'water_glossy'
        # Wasser: Mischung aus Spiegelung und Eigenfarbe (dunkle Tiefe)
        diff = N('ShaderNodeBsdfDiffuse')
        diff.inputs['Color'].default_value = (0.02, 0.05, 0.05, 1)
        diff.name = 'water_deep'
        mixw = N('ShaderNodeMixShader')
        mixw.inputs['Fac'].default_value = 0.65
        L(diff.outputs['BSDF'], mixw.inputs[1])
        L(base.outputs['BSDF'], mixw.inputs[2])
        base = mixw
    geo = N('ShaderNodeNewGeometry')
    sub = N('ShaderNodeVectorMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[1].default_value = tuple(CAM)
    L(geo.outputs['Position'], sub.inputs[0])
    dist = N('ShaderNodeVectorMath')
    dist.operation = 'LENGTH'
    L(sub.outputs['Vector'], dist.inputs[0])
    kmul = N('ShaderNodeMath')
    kmul.operation = 'MULTIPLY'
    kmul.name = 'fog_k'
    kmul.inputs[1].default_value = -mood['fog_k']
    L(dist.outputs['Value'], kmul.inputs[0])
    ex = N('ShaderNodeMath')
    ex.operation = 'EXPONENT'
    L(kmul.outputs['Value'], ex.inputs[0])
    fd = N('ShaderNodeMath')
    fd.operation = 'SUBTRACT'
    fd.inputs[0].default_value = 1.0
    L(ex.outputs['Value'], fd.inputs[1])
    # Talnebel: Hoehe unter valley_h, mit Rauschen
    sep = N('ShaderNodeSeparateXYZ')
    L(geo.outputs['Position'], sep.inputs[0])
    hz = N('ShaderNodeMath')
    hz.operation = 'SUBTRACT'
    hz.name = 'valley_h'
    hz.inputs[0].default_value = mood['valley_h']
    L(sep.outputs['Z'], hz.inputs[1])
    hr = N('ShaderNodeMath')
    hr.operation = 'DIVIDE'
    hr.use_clamp = True
    hr.inputs[1].default_value = 90.0
    L(hz.outputs['Value'], hr.inputs[0])
    nz = N('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = 0.0035
    nz.inputs['Detail'].default_value = 3.0
    L(geo.outputs['Position'], nz.inputs['Vector'])
    nzr = N('ShaderNodeMapRange')
    nzr.inputs['From Min'].default_value = 0.35
    nzr.inputs['From Max'].default_value = 0.7
    L(nz.outputs['Fac'], nzr.inputs['Value'])
    hf = N('ShaderNodeMath')
    hf.operation = 'MULTIPLY'
    L(hr.outputs['Value'], hf.inputs[0])
    L(nzr.outputs['Result'], hf.inputs[1])
    hf2 = N('ShaderNodeMath')
    hf2.operation = 'MULTIPLY'
    hf2.inputs[1].default_value = 0.92
    L(hf.outputs['Value'], hf2.inputs[0])
    # Nur ab 150 m Abstand (nahe Boden nicht zunebeln)
    near = N('ShaderNodeMath')
    near.operation = 'DIVIDE'
    near.use_clamp = True
    near.inputs[1].default_value = 500.0
    L(dist.outputs['Value'], near.inputs[0])
    hf3 = N('ShaderNodeMath')
    hf3.operation = 'MULTIPLY'
    L(hf2.outputs['Value'], hf3.inputs[0])
    L(near.outputs['Value'], hf3.inputs[1])
    fmax = N('ShaderNodeMath')
    fmax.operation = 'MAXIMUM'
    fmax.use_clamp = True
    L(fd.outputs['Value'], fmax.inputs[0])
    L(hf3.outputs['Value'], fmax.inputs[1])
    # Nebelfarbe nach Blickrichtung zur Sonne
    nrm = N('ShaderNodeVectorMath')
    nrm.operation = 'NORMALIZE'
    L(sub.outputs['Vector'], nrm.inputs[0])
    dot = N('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    dot.name = 'sun_dir'
    L(nrm.outputs['Vector'], dot.inputs[0])
    sunq = N('ShaderNodeMapRange')
    sunq.inputs['From Min'].default_value = -0.2
    sunq.inputs['From Max'].default_value = 1.0
    sunq.clamp = True
    L(dot.outputs['Value'], sunq.inputs['Value'])
    fogc = N('ShaderNodeMix')
    fogc.data_type = 'RGBA'
    fogc.name = 'fog_col'
    L(sunq.outputs['Result'], fogc.inputs[0])
    emi = N('ShaderNodeEmission')
    L(fogc.outputs[2], emi.inputs['Color'])
    mix = N('ShaderNodeMixShader')
    L(fmax.outputs['Value'], mix.inputs['Fac'])
    L(base.outputs[0], mix.inputs[1])
    L(emi.outputs['Emission'], mix.inputs[2])
    L(mix.outputs['Shader'], out.inputs['Surface'])
    return mat


def set_material_mood(mat, mood, sun_vec):
    nt = mat.node_tree
    nt.nodes['fog_k'].inputs[1].default_value = -mood['fog_k']
    nt.nodes['valley_h'].inputs[0].default_value = mood['valley_h']
    nt.nodes['sun_dir'].inputs[1].default_value = tuple(sun_vec)
    fc = nt.nodes['fog_col']
    # Mix: A = Gegenseite (Faktor 0), B = Sonnenseite (Faktor 1)
    fc.inputs[6].default_value = tuple(mood['fog_b']) + (1,)
    fc.inputs[7].default_value = tuple(mood['fog_a']) + (1,)
    if 'tint' in nt.nodes:
        nt.nodes['tint'].inputs[7].default_value = tuple(mood['tint']) + (1,)
    if 'water_glossy' in nt.nodes:
        nt.nodes['water_glossy'].inputs['Color'].default_value = tuple(mood['water']) + (1,)


# ---------------------------------------------------------------- Himmel
def build_world(mood, sun_vec):
    w = bpy.data.worlds.get('Aussicht') or bpy.data.worlds.new('Aussicht')
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    N = nt.nodes.new
    L = nt.links.new
    out = N('ShaderNodeOutputWorld')
    tc = N('ShaderNodeTexCoord')
    sep = N('ShaderNodeSeparateXYZ')
    L(tc.outputs['Generated'], sep.inputs[0])
    # Verlauf Horizont -> Zenit
    up = N('ShaderNodeMath')
    up.operation = 'POWER'
    up.use_clamp = True
    up.inputs[1].default_value = 0.55
    zc = N('ShaderNodeMath')
    zc.operation = 'MAXIMUM'
    zc.inputs[1].default_value = 0.0
    L(sep.outputs['Z'], zc.inputs[0])
    L(zc.outputs['Value'], up.inputs[0])
    grad = N('ShaderNodeMix')
    grad.data_type = 'RGBA'
    L(up.outputs['Value'], grad.inputs[0])
    grad.inputs[6].default_value = tuple(mood['hor']) + (1,)
    grad.inputs[7].default_value = tuple(mood['zen']) + (1,)
    # Sonnenglut am Horizont: Sonnenrichtung heller
    sd = N('ShaderNodeVectorMath')
    sd.operation = 'DOT_PRODUCT'
    sd.inputs[1].default_value = tuple(sun_vec)
    L(tc.outputs['Generated'], sd.inputs[0])
    sdc = N('ShaderNodeMath')
    sdc.operation = 'MAXIMUM'
    sdc.inputs[1].default_value = 0.0
    L(sd.outputs['Value'], sdc.inputs[0])
    glow_p = N('ShaderNodeMath')
    glow_p.operation = 'POWER'
    glow_p.inputs[1].default_value = 9.0
    L(sdc.outputs['Value'], glow_p.inputs[0])
    glow = N('ShaderNodeMix')
    glow.data_type = 'RGBA'
    glow.blend_type = 'ADD'
    glow.inputs[0].default_value = 1.0
    L(grad.outputs[2], glow.inputs[6])
    gcol = N('ShaderNodeVectorMath')
    gcol.operation = 'SCALE'
    gcol.inputs[0].default_value = tuple(mood['sun_col'])
    L(glow_p.outputs['Value'], gcol.inputs['Scale'])
    gcol.inputs['Scale'].default_value = 0.0
    L(glow_p.outputs['Value'], gcol.inputs['Scale'])
    gmul = N('ShaderNodeVectorMath')
    gmul.operation = 'SCALE'
    gmul.inputs['Scale'].default_value = 0.9 * mood['disc'] + 0.15
    L(gcol.outputs['Vector'], gmul.inputs[0])
    L(gmul.outputs['Vector'], glow.inputs[7])
    # Wolken: Perspektiv-Ebene (xy / (z + 0.12)), zwei Rauschen mit Versatz zur Sonne -> Licht/Schatten
    den = N('ShaderNodeMath')
    den.operation = 'ADD'
    den.inputs[1].default_value = 0.14
    L(zc.outputs['Value'], den.inputs[0])
    xy = N('ShaderNodeCombineXYZ')
    L(sep.outputs['X'], xy.inputs['X'])
    L(sep.outputs['Y'], xy.inputs['Y'])
    pv = N('ShaderNodeVectorMath')
    pv.operation = 'DIVIDE'
    pv.inputs[1].default_value = (1, 1, 1)
    L(xy.outputs['Vector'], pv.inputs[0])
    dv = N('ShaderNodeCombineXYZ')
    L(den.outputs['Value'], dv.inputs['X'])
    L(den.outputs['Value'], dv.inputs['Y'])
    L(den.outputs['Value'], dv.inputs['Z'])
    L(dv.outputs['Vector'], pv.inputs[1])
    n1 = N('ShaderNodeTexNoise')
    n1.inputs['Scale'].default_value = 1.6
    n1.inputs['Detail'].default_value = 5.0
    n1.inputs['Roughness'].default_value = 0.6
    L(pv.outputs['Vector'], n1.inputs['Vector'])
    off = N('ShaderNodeVectorMath')
    off.operation = 'ADD'
    sx, sy = sun_vec[0], sun_vec[1]
    ln = max(math.hypot(sx, sy), 1e-3)
    off.inputs[1].default_value = (sx / ln * 0.09, sy / ln * 0.09, 0)
    L(pv.outputs['Vector'], off.inputs[0])
    n2 = N('ShaderNodeTexNoise')
    n2.inputs['Scale'].default_value = 1.6
    n2.inputs['Detail'].default_value = 5.0
    n2.inputs['Roughness'].default_value = 0.6
    L(off.outputs['Vector'], n2.inputs['Vector'])
    cov = mood['cloud']
    mask = N('ShaderNodeMapRange')
    mask.inputs['From Min'].default_value = 0.78 - cov * 0.38
    mask.inputs['From Max'].default_value = 0.9 - cov * 0.38
    mask.clamp = True
    L(n1.outputs['Fac'], mask.inputs['Value'])
    hfade = N('ShaderNodeMapRange')
    hfade.inputs['From Min'].default_value = 0.0
    hfade.inputs['From Max'].default_value = 0.3
    hfade.clamp = True
    L(sep.outputs['Z'], hfade.inputs['Value'])
    mfin = N('ShaderNodeMath')
    mfin.operation = 'MULTIPLY'
    L(mask.outputs['Result'], mfin.inputs[0])
    L(hfade.outputs['Result'], mfin.inputs[1])
    lit = N('ShaderNodeMath')
    lit.operation = 'SUBTRACT'
    L(n1.outputs['Fac'], lit.inputs[0])
    L(n2.outputs['Fac'], lit.inputs[1])
    litr = N('ShaderNodeMapRange')
    litr.inputs['From Min'].default_value = -0.12
    litr.inputs['From Max'].default_value = 0.12
    litr.clamp = True
    L(lit.outputs['Value'], litr.inputs['Value'])
    ccol = N('ShaderNodeMix')
    ccol.data_type = 'RGBA'
    ccol.inputs[6].default_value = tuple(mood['cloud_dark']) + (1,)
    ccol.inputs[7].default_value = tuple(mood['cloud_lit']) + (1,)
    L(litr.outputs['Result'], ccol.inputs[0])
    sky = N('ShaderNodeMix')
    sky.data_type = 'RGBA'
    L(mfin.outputs['Value'], sky.inputs[0])
    L(glow.outputs[2], sky.inputs[6])
    L(ccol.outputs[2], sky.inputs[7])
    # Sonnenscheibe
    disc = N('ShaderNodeMath')
    disc.operation = 'GREATER_THAN'
    disc.inputs[1].default_value = math.cos(math.radians(1.1))
    L(sd.outputs['Value'], disc.inputs[0])
    dmul = N('ShaderNodeMath')
    dmul.operation = 'MULTIPLY'
    dmul.inputs[1].default_value = 40.0 * mood['disc']
    L(disc.outputs['Value'], dmul.inputs[0])
    dcol = N('ShaderNodeVectorMath')
    dcol.operation = 'SCALE'
    dcol.inputs[0].default_value = (1.0, 0.92, 0.7)
    L(dmul.outputs['Value'], dcol.inputs['Scale'])
    dmask = N('ShaderNodeMath')
    dmask.operation = 'SUBTRACT'
    dmask.inputs[0].default_value = 1.0
    dmask.use_clamp = True
    L(mfin.outputs['Value'], dmask.inputs[1])
    dcol2 = N('ShaderNodeVectorMath')
    dcol2.operation = 'SCALE'
    L(dcol.outputs['Vector'], dcol2.inputs[0])
    L(dmask.outputs['Value'], dcol2.inputs['Scale'])
    final = N('ShaderNodeMix')
    final.data_type = 'RGBA'
    final.blend_type = 'ADD'
    final.inputs[0].default_value = 1.0
    L(sky.outputs[2], final.inputs[6])
    L(dcol2.outputs['Vector'], final.inputs[7])
    bg = N('ShaderNodeBackground')
    bg.inputs['Strength'].default_value = mood['ambient']
    L(final.outputs[2], bg.inputs['Color'])
    L(bg.outputs['Background'], out.inputs['Surface'])


# ---------------------------------------------------------------- Szene
def build_scene():
    rng = np.random.default_rng(SEED)
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    mat_land = make_material('M_land', 'land', MOOD[MOODS[0]])
    mat_water = make_material('M_water', 'water', MOOD[MOODS[0]])

    # Gelaende: Gitter, in der Naehe feiner (Kamera-nahe Zellen sind sichtbar)
    t0 = time.time()
    g = np.linspace(-EXTENT / 2, EXTENT / 2, CELLS + 1)
    # nichtlineare Verteilung: dichter um den Ursprung
    g = np.sign(g) * (np.abs(g) / (EXTENT / 2)) ** 1.35 * (EXTENT / 2)
    gx, gy = np.meshgrid(g, g)
    # leicht verwackelte Gitterpunkte -> Low-Poly-Facetten statt Raster
    gz = height(gx, gy)
    d = river_dist(gx, gy)
    verts = np.stack([gx, gy, gz], axis=2).reshape(-1, 3)
    n = CELLS + 1
    ii = np.arange(n * n).reshape(n, n)
    a, b, c, e = ii[:-1, :-1], ii[:-1, 1:], ii[1:, 1:], ii[1:, :-1]
    # Diagonale wechselnd -> weniger Raster
    sw = ((np.arange(n - 1)[:, None] + np.arange(n - 1)[None, :]) % 2) == 0
    f1 = np.where(sw[..., None], np.stack([a, b, c], -1), np.stack([a, b, e], -1))
    f2 = np.where(sw[..., None], np.stack([a, c, e], -1), np.stack([b, c, e], -1))
    faces = np.concatenate([f1.reshape(-1, 3), f2.reshape(-1, 3)])
    # Farben: Gras-/Waldboden, Fels ab Steigung/Hoehe, Ufer sandig
    zf = gz.reshape(-1)
    gxf, gyf = gx.reshape(-1), gy.reshape(-1)
    gdy, gdx = np.gradient(gz, g, g)
    slope = np.hypot(gdx, gdy).reshape(-1)
    col = np.zeros((len(zf), 3), dtype=np.float32)
    forest_gr = np.array([0.05, 0.18, 0.07])
    rock = np.array([0.1, 0.1, 0.09])
    sand = np.array([0.55, 0.47, 0.32])
    t_rock = np.clip((slope - 0.95) / 0.4, 0, 1) + np.clip((zf - 700.0) / 150.0, 0, 1)
    t_rock = np.clip(t_rock, 0, 1)[:, None]
    col[:] = forest_gr * (1 - t_rock) + rock * t_rock
    t_sand = np.clip((6.0 - (zf - RIVER_Z)) / 5.0, 0, 1)[:, None]
    col = col * (1 - t_sand) + sand * t_sand
    # Pro-Facette Farbvariation per Vertex-Rauschen
    col *= (0.88 + 0.24 * vnoise(gxf / 30.0, gyf / 30.0, 4))[:, None]
    mesh_from_tris('Gelaende', verts, faces, col, mat_land)
    # Wasser
    wv = np.array([[-EXTENT / 2, -EXTENT / 2, RIVER_Z], [EXTENT / 2, -EXTENT / 2, RIVER_Z],
                   [EXTENT / 2, EXTENT / 2, RIVER_Z], [-EXTENT / 2, EXTENT / 2, RIVER_Z]], dtype=np.float32)
    mesh_from_tris('Wasser', wv, np.array([[0, 1, 2], [0, 2, 3]]), np.zeros((4, 3)), mat_water)
    print('Gelaende', len(faces), 'Dreiecke', round(time.time() - t0, 1), 's')

    # Baeume
    t0 = time.time()
    m = int(TREES * 1.5)
    ang = rng.uniform(0, 2 * np.pi, m)
    rad = FOREST_R * np.sqrt(rng.uniform(0.0, 1.0, m))
    rad = np.maximum(rad, 0.0)
    px, py = rad * np.cos(ang), rad * np.sin(ang)
    pz = height(px, py)
    dd = river_dist(px, py)
    # Steigung per Differenzen
    sl = np.hypot(height(px + 8, py) - height(px - 8, py), height(px, py + 8) - height(px, py - 8)) / 16.0
    ok = (dd > 120) & (pz > RIVER_Z + 1.6) & (sl < 0.95) & (pz < 700) & (np.hypot(px - CAM[0], py - CAM[1]) > 28)
    # Bewuchs-Dichte: oben lichter
    ok &= rng.uniform(0, 1, m) < np.clip(1.45 - pz / 600.0, 0.4, 1.0)
    idx = np.nonzero(ok)[0][:TREES]
    px, py, pz = px[idx], py[idx], pz[idx]
    n_t = len(idx)
    r_xy = np.hypot(px, py)
    kind = rng.uniform(0, 1, n_t)
    emerg = kind > 0.99
    # Kronenradius
    cr = rng.uniform(7.0, 12.0, n_t) * (1.0 + r_xy / 3500.0) * np.clip((dd[idx] - 100.0) / 260.0, 0.4, 1.0)
    th = rng.uniform(11.0, 20.0, n_t)  # Stammhoehe bis Kronenansatz
    greens = np.array([[0.05, 0.24, 0.1], [0.14, 0.38, 0.12], [0.04, 0.2, 0.11], [0.1, 0.28, 0.09],
                       [0.04, 0.24, 0.2], [0.07, 0.32, 0.14]], dtype=np.float32)
    ci = rng.integers(0, len(greens), n_t)
    cols = greens[ci] * rng.uniform(0.85, 1.15, (n_t, 1)).astype(np.float32)
    bloom = rng.uniform(0, 1, n_t) < 0.012
    cols[bloom] = np.array([[0.95, 0.8, 0.2], [0.9, 0.35, 0.55], [0.95, 0.5, 0.15]], dtype=np.float32)[
        rng.integers(0, 3, bloom.sum())]
    bark = np.array([0.22, 0.17, 0.12], dtype=np.float32)
    near_m = r_xy < 750
    for nm, sel, sub in (('Kronen_nah', near_m, 2), ('Kronen_fern', ~near_m, 1)):
        s_ = sel & ~emerg
        pos = np.stack([px[s_], py[s_], pz[s_] + th[s_]], 1)
        sc3 = np.stack([cr[s_], cr[s_] * rng.uniform(0.85, 1.1, s_.sum()), cr[s_] * rng.uniform(0.45, 0.7, s_.sum())], 1)
        v, f, c = instances(icosphere_template(sub), pos, sc3, rng.uniform(0, 6.28, s_.sum()), cols[s_])
        mesh_from_tris(nm, v, f, c, mat_land)
        # Stamm
        pos = np.stack([px[s_], py[s_], pz[s_] - 1.0], 1)
        sc3 = np.stack([cr[s_] * 0.1, cr[s_] * 0.1, th[s_] + 1.0], 1)
        v, f, c = instances(cone_template(5), pos, sc3, rng.uniform(0, 6.28, s_.sum()),
                            np.tile(bark, (s_.sum(), 1)))
        mesh_from_tris(nm.replace('Kronen', 'Staemme'), v, f, c, mat_land)
    # Riesen-Schirmbaeume (Emergent): hoher Stamm, flache breite Schirmkrone (zwei Schichten)
    e = np.nonzero(emerg & (pz > RIVER_Z + 3))[0]
    print('Riesen', len(e))
    if len(e):
        eh = rng.uniform(55.0, 90.0, len(e))
        er = rng.uniform(26.0, 42.0, len(e))
        pos = np.stack([px[e], py[e], pz[e] - 1.0], 1)
        sc3 = np.stack([er * 0.09, er * 0.09, eh], 1)
        v, f, c = instances(cone_template(6), pos, sc3, rng.uniform(0, 6.28, len(e)), np.tile(bark, (len(e), 1)))
        mesh_from_tris('Riesen_Stamm', v, f, c, mat_land)
        for layer, (dz, sr, sz) in enumerate(((0.0, 1.0, 0.22), (0.12, 0.7, 0.2))):
            pos = np.stack([px[e], py[e], pz[e] + eh * (0.92 + dz * 0.25)], 1)
            sc3 = np.stack([er * sr, er * sr, er * sz], 1)
            gcol = cols[e] * (1.0 + 0.15 * layer)
            v, f, c = instances(icosphere_template(2), pos, sc3, rng.uniform(0, 6.28, len(e)), gcol)
            mesh_from_tris('Riesen_Krone%d' % layer, v, f, c, mat_land)
    print('Baeume', n_t, round(time.time() - t0, 1), 's')

    # Kamera
    cam = bpy.data.cameras.new('Pano')
    cam.type = 'PANO'
    try:
        cam.panorama_type = 'EQUIRECTANGULAR'
    except Exception:
        cam.cycles.panorama_type = 'EQUIRECTANGULAR'
    cam.clip_start = 1.0
    cam.clip_end = 20000.0
    try:
        cam.latitude_min, cam.latitude_max = -math.pi / 2, math.pi / 2
        cam.longitude_min, cam.longitude_max = -math.pi, math.pi
    except Exception:
        pass
    co = bpy.data.objects.new('Pano', cam)
    sc.collection.objects.link(co)
    co.location = tuple(CAM)
    co.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = co
    # Sonne
    sun = bpy.data.lights.new('Sonne', 'SUN')
    sun.angle = math.radians(1.5)
    so = bpy.data.objects.new('Sonne', sun)
    sc.collection.objects.link(so)
    return mat_land, mat_water, sun, so


def sun_vector(el, az):
    e, a = math.radians(el), math.radians(az)
    # Azimut 0 = +Y (Bildmitte), 90 = +X
    return (math.cos(e) * math.sin(a), math.cos(e) * math.cos(a), math.sin(e))


def setup_render():
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 3
    sc.cycles.diffuse_bounces = 2
    sc.cycles.glossy_bounces = 2
    sc.cycles.transmission_bounces = 0
    sc.cycles.use_adaptive_sampling = True
    sc.render.resolution_x = RES_W
    sc.render.resolution_y = RES_W // 2
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'
    sc.render.image_settings.file_format = 'JPEG'
    sc.render.image_settings.quality = 92
    sc.render.image_settings.color_mode = 'RGB'


def reencode(path):
    """Blender schreibt JPEG mit ICC-Profil, das Godot nicht laedt: mit PIL (System-Python) neu kodieren."""
    import shutil
    import subprocess
    py = shutil.which('python') or shutil.which('python3')
    if not py:
        print('WARNUNG: kein System-Python, JPEG nicht neu kodiert (Godot-Import koennte scheitern)')
        return
    code = ("import sys;from PIL import Image;"
            "p=sys.argv[1];Image.open(p).convert('RGB').save(p,'JPEG',quality=90,optimize=True,subsampling=0)")
    res = subprocess.run([py, '-c', code, path], capture_output=True, text=True)
    if res.returncode != 0:
        print('WARNUNG: Neu-Kodierung fehlgeschlagen:', res.stderr[-200:])


def main():
    os.makedirs(OUT, exist_ok=True)
    t_all = time.time()
    mat_land, mat_water, sun, so = build_scene()
    setup_render()
    for name in MOODS:
        m = MOOD[name]
        sv = sun_vector(m['sun_el'], m['sun_az'])
        build_world(m, sv)
        sun.energy = m['sun_str']
        sun.color = m['sun_col']
        so.rotation_euler = Vector(sv).to_track_quat('Z', 'Y').to_euler()
        for mat in (mat_land, mat_water):
            set_material_mood(mat, m, sv)
        t0 = time.time()
        path = os.path.join(OUT, 'aussicht_%s.jpg' % name)
        bpy.context.scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        reencode(path)
        print('Render', name, round(time.time() - t0, 1), 's', os.path.getsize(path) // 1024, 'KB')
    print('Gesamt', round(time.time() - t_all, 1), 's')


main()
