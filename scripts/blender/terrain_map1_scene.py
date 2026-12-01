"""Vorschau-Szene fuer Karte 1 (nur in Blender, aufgerufen von terrain_map1.py).

Baut Gelaende, Wasser, Wasserfaelle, Kronendach (Spiel-Baummodelle aus assets/models/trees als
Instanzen), Dorf- und Lager-Platzhalter, Sonne und Himmel; rendert die Vorschauen nach
docs/art/preview_map1_*.png und speichert assets/terrain/map1/source/map1.blend.
Licht wird nur fuer die Vorschau gesetzt, nichts davon wird ins Spiel exportiert.
"""
import os
import math
import time
import zlib

import numpy as np
import bpy
from mathutils import Vector

import terrain_map1 as T

ROOT = T.ROOT
SRC_DIR = os.path.join(T.OUT_DIR, "source")
RES = (1600, 900)
SAMPLES = int(os.environ.get("MAP1_SAMPLES", "48"))
VIEWS_ENV = os.environ.get("MAP1_VIEWS", "")
HAZE = (0.96, 0.86, 0.68)


def log(*a):
    T.log("[Szene]", *a)


# =============================================================================================
# Hilfen
# =============================================================================================
def bl(x, z, y):
    """Welt (x, z, Hoehe) -> Blender-Vektor."""
    return Vector((float(x), -float(z), float(y)))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)


def coll(name, parent=None):
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    p = parent or bpy.context.scene.collection
    if c.name not in [x.name for x in p.children]:
        p.children.link(c)
    return c


def grid_mesh(name, Hs, cell, x0, z0, mask_faces=None, zfill=None):
    """Gittermesh aus Hoehen (Zeilen = z, Spalten = x). mask_faces: (n-1, n-1) bool."""
    n0, n1 = Hs.shape
    xs = x0 + cell * np.arange(n1)
    zs = z0 + cell * np.arange(n0)
    X, Z = np.meshgrid(xs, zs)
    co = np.stack([X, -Z, Hs], -1).reshape(-1, 3).astype(np.float32)
    idx = np.arange(n0 * n1).reshape(n0, n1)
    a = idx[:-1, :-1]
    b = idx[:-1, 1:]
    c = idx[1:, 1:]
    d = idx[1:, :-1]
    # Blender-Normalen nach oben: Reihenfolge (a, d, c, b) wegen Y = -z
    quads = np.stack([a, d, c, b], -1)
    if mask_faces is not None:
        quads = quads[mask_faces]
    quads = quads.reshape(-1, 4)
    if mask_faces is not None:
        used = np.unique(quads)
        remap = np.full(n0 * n1, -1, np.int64)
        remap[used] = np.arange(len(used))
        co = co[used]
        quads = remap[quads]
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(co))
    me.vertices.foreach_set("co", co.ravel())
    nf = len(quads)
    me.loops.add(nf * 4)
    me.loops.foreach_set("vertex_index", quads.ravel().astype(np.int32))
    me.polygons.add(nf)
    me.polygons.foreach_set("loop_start", (np.arange(nf) * 4).astype(np.int32))
    me.update(calc_edges=True)
    return me


def obj(name, data, c):
    o = bpy.data.objects.new(name, data)
    c.objects.link(o)
    return o


def img_from(name, rgba):
    """rgba: (h, w, 4) float 0..1, Zeile 0 = Norden."""
    h, w, _ = rgba.shape
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.pixels.foreach_set(rgba[::-1].astype(np.float32).ravel())
    im.pack()
    return im


def img_data(name, a):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=False, float_buffer=True, is_data=True)
    px = np.zeros((h, w, 4), np.float32)
    px[..., 0] = a[::-1]
    px[..., 1] = a[::-1]
    px[..., 2] = a[::-1]
    px[..., 3] = 1.0
    im.pixels.foreach_set(px.ravel())
    im.pack()
    im.colorspace_settings.is_data = True
    return im


# =============================================================================================
# Materialien
# =============================================================================================
def map_uv_nodes(nt):
    """Welt-XY (Blender) -> Karten-UV 0..1 (u = Osten, v = Norden)."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Location"].default_value = (0.5, 0.5, 0.0)
    mp.inputs["Scale"].default_value = (1.0 / (2 * T.MAP_HALF), 1.0 / (2 * T.MAP_HALF), 1.0)
    # Mapping: (p * scale) + loc  -> fuer Typ POINT: rot(scale(p)) + loc
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    return tc, mp


def atmo_group(fog_img, hm_img):
    """Knotengruppe: mischt ein Shader-Ergebnis mit Dunst (Entfernung) und Bodennebel
    (fog.png, nur nahe am Gelaende)."""
    if "Atmo" in bpy.data.node_groups:
        return bpy.data.node_groups["Atmo"]
    g = bpy.data.node_groups.new("Atmo", "ShaderNodeTree")
    g.interface.new_socket("Shader", in_out="INPUT", socket_type="NodeSocketShader")
    g.interface.new_socket("Shader", in_out="OUTPUT", socket_type="NodeSocketShader")
    N = g.nodes
    L = g.links
    gi = N.new("NodeGroupInput")
    go = N.new("NodeGroupOutput")
    cam = N.new("ShaderNodeCameraData")
    geo = N.new("ShaderNodeNewGeometry")
    # Karten-UV aus Weltposition
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(geo.outputs["Position"], sep.inputs[0])
    u = N.new("ShaderNodeMath")
    u.operation = "MULTIPLY_ADD"
    u.inputs[1].default_value = 1.0 / (2 * T.MAP_HALF)
    u.inputs[2].default_value = 0.5
    L.new(sep.outputs[0], u.inputs[0])
    v = N.new("ShaderNodeMath")
    v.operation = "MULTIPLY_ADD"
    v.inputs[1].default_value = 1.0 / (2 * T.MAP_HALF)
    v.inputs[2].default_value = 0.5
    L.new(sep.outputs[1], v.inputs[0])
    cmb = N.new("ShaderNodeCombineXYZ")
    L.new(u.outputs[0], cmb.inputs[0])
    L.new(v.outputs[0], cmb.inputs[1])
    ft = N.new("ShaderNodeTexImage")
    ft.image = fog_img
    ft.interpolation = "Cubic"
    ft.extension = "EXTEND"
    L.new(cmb.outputs[0], ft.inputs[0])
    ht = N.new("ShaderNodeTexImage")
    ht.image = hm_img
    ht.extension = "EXTEND"
    L.new(cmb.outputs[0], ht.inputs[0])
    # Hoehe ueber Gelaende
    above = N.new("ShaderNodeMath")
    above.operation = "SUBTRACT"
    L.new(sep.outputs[2], above.inputs[0])
    L.new(ht.outputs[0], above.inputs[1])
    hf = N.new("ShaderNodeMapRange")
    hf.inputs["From Min"].default_value = 2.0
    hf.inputs["From Max"].default_value = 70.0
    hf.inputs["To Min"].default_value = 1.0
    hf.inputs["To Max"].default_value = 0.0
    L.new(above.outputs[0], hf.inputs["Value"])
    # Nebel-Dichte = fog^2 * Hoehenfaktor * k_fog
    f2 = N.new("ShaderNodeMath")
    f2.operation = "POWER"
    f2.inputs[1].default_value = 2.0
    L.new(ft.outputs[0], f2.inputs[0])
    fd = N.new("ShaderNodeMath")
    fd.operation = "MULTIPLY"
    L.new(f2.outputs[0], fd.inputs[0])
    L.new(hf.outputs[0], fd.inputs[1])
    kfog = N.new("ShaderNodeMath")
    kfog.operation = "MULTIPLY"
    kfog.inputs[1].default_value = 0.0
    kfog.label = "k_fog"
    kfog.name = "k_fog"
    L.new(fd.outputs[0], kfog.inputs[0])
    dens = N.new("ShaderNodeMath")
    dens.operation = "ADD"
    dens.inputs[1].default_value = 0.00009
    dens.label = "k_haze"
    dens.name = "k_haze"
    L.new(kfog.outputs[0], dens.inputs[0])
    tau = N.new("ShaderNodeMath")
    tau.operation = "MULTIPLY"
    L.new(dens.outputs[0], tau.inputs[0])
    L.new(cam.outputs["View Distance"], tau.inputs[1])
    ex = N.new("ShaderNodeMath")
    ex.operation = "MULTIPLY"
    ex.inputs[1].default_value = -1.0
    L.new(tau.outputs[0], ex.inputs[0])
    e2 = N.new("ShaderNodeMath")
    e2.operation = "EXPONENT"
    L.new(ex.outputs[0], e2.inputs[0])
    fac = N.new("ShaderNodeMath")
    fac.operation = "SUBTRACT"
    fac.inputs[0].default_value = 1.0
    L.new(e2.outputs[0], fac.inputs[1])
    cl = N.new("ShaderNodeMath")
    cl.operation = "MINIMUM"
    cl.inputs[1].default_value = 0.92
    L.new(fac.outputs[0], cl.inputs[0])
    em = N.new("ShaderNodeEmission")
    em.name = "haze_em"
    em.inputs["Color"].default_value = (*HAZE, 1.0)
    em.inputs["Strength"].default_value = 1.0
    mix = N.new("ShaderNodeMixShader")
    L.new(cl.outputs[0], mix.inputs[0])
    L.new(gi.outputs[0], mix.inputs[1])
    L.new(em.outputs[0], mix.inputs[2])
    L.new(mix.outputs[0], go.inputs[0])
    return g


def wrap_atmo(mat, atmo):
    nt = mat.node_tree
    out = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
    if not out.inputs["Surface"].links:
        return
    src = out.inputs["Surface"].links[0].from_socket
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = atmo
    nt.links.new(src, gn.inputs[0])
    nt.links.new(gn.outputs[0], out.inputs["Surface"])


def terrain_albedo(G):
    """Bodenfarben (4 m/px) aus Biomen und Masken - nur Vorschau."""
    b = G["biome_m"]
    Hm = G["Hm"]
    Xm, Zm = G["XZm"]
    nz = T.fbm(Xm, Zm, 35.0, 3, T.SEED + 900)
    nz2 = T.fbm(Xm, Zm, 220.0, 3, T.SEED + 901)
    pal = np.array([
        [0.06, 0.13, 0.04], [0.08, 0.15, 0.06], [0.20, 0.26, 0.10], [0.05, 0.12, 0.05],
        [0.40, 0.37, 0.32], [0.93, 0.95, 0.98], [0.86, 0.76, 0.52], [0.52, 0.42, 0.30],
        [0.58, 0.48, 0.32], [0.45, 0.40, 0.28]])
    col = pal[b]
    col = col * (0.88 + 0.12 * nz[..., None]) * (0.92 + 0.1 * nz2[..., None])
    rock = G["mask_rock"][..., None]
    # Fels mit Schichtbaendern (Tepui-Waende)
    band = 0.5 + 0.5 * np.sin(Hm / 7.0 + 2.0 * nz)
    rockc = np.stack([0.42 + 0.10 * band, 0.36 + 0.08 * band, 0.30 + 0.06 * band], -1)
    col = col * (1 - rock) + rockc * rock
    sand = G["mask_sand"][..., None]
    col = col * (1 - sand) + np.array([0.86, 0.77, 0.54]) * sand
    mud = G["mask_mud"][..., None] * 0.8
    col = col * (1 - mud) + np.array([0.36, 0.30, 0.20]) * mud
    path = G["mask_path"][..., None]
    col = col * (1 - path) + np.array([0.62, 0.50, 0.34]) * path
    snow = (b == 5)[..., None]
    col = np.where(snow, np.array([0.93, 0.95, 0.98]), col)
    # Unterwasser: Sand -> dunkler
    dep = G["dep_m"][..., None]
    uw = np.clip(dep / 6.0, 0, 1)
    col = np.where(dep > 0, np.array([0.70, 0.63, 0.45]) * (1 - uw) + np.array([0.22, 0.26, 0.22]) * uw, col)
    camp = (b == 8)[..., None]
    col = np.where(camp, np.array([0.60, 0.50, 0.34]), col)
    ao = G["ao"][..., None]
    col = col * (0.55 + 0.45 * ao)
    rgba = np.concatenate([np.clip(col, 0, 1), np.ones(col.shape[:2] + (1,))], -1)
    return rgba


def mat_terrain(alb_img, atmo):
    m = bpy.data.materials.new("map1_terrain")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.95
    tc, mp = map_uv_nodes(nt)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = alb_img
    tex.interpolation = "Linear"
    tex.extension = "EXTEND"
    nt.links.new(mp.outputs[0], tex.inputs[0])
    # steile Flaechen: Felsfarbe mit horizontalen Schichtbaendern (Tepui-Waende, Felsnadeln)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sepn = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], sepn.inputs[0])
    steep = nt.nodes.new("ShaderNodeMapRange")
    steep.inputs["From Min"].default_value = 0.62
    steep.inputs["From Max"].default_value = 0.42
    nt.links.new(sepn.outputs[2], steep.inputs["Value"])
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "Z"
    wave.inputs["Scale"].default_value = 0.03
    wave.inputs["Distortion"].default_value = 6.0
    wave.inputs["Detail"].default_value = 3.0
    nt.links.new(tc.outputs["Object"], wave.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.08
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    mixf = nt.nodes.new("ShaderNodeMath")
    mixf.operation = "MULTIPLY_ADD"
    mixf.inputs[1].default_value = 0.35
    nt.links.new(wave.outputs["Fac"], mixf.inputs[0])
    nt.links.new(nz.outputs["Fac"], mixf.inputs[2])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    el = ramp.color_ramp.elements
    el[0].position = 0.2
    el[0].color = (0.13, 0.09, 0.07, 1)
    el[1].position = 1.0
    el[1].color = (0.50, 0.37, 0.26, 1)
    e = el.new(0.55)
    e.color = (0.30, 0.21, 0.15, 1)
    nt.links.new(mixf.outputs[0], ramp.inputs[0])
    # Moos/Bewuchs auf Simsen
    moss = nt.nodes.new("ShaderNodeMix")
    moss.data_type = "RGBA"
    nz2 = nt.nodes.new("ShaderNodeTexNoise")
    nz2.inputs["Scale"].default_value = 0.05
    nt.links.new(tc.outputs["Object"], nz2.inputs["Vector"])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = 0.42
    mr.inputs["From Max"].default_value = 0.6
    nt.links.new(nz2.outputs["Fac"], mr.inputs["Value"])
    nt.links.new(mr.outputs[0], moss.inputs["Factor"])
    smap = nt.nodes.new("ShaderNodeMapping")
    smap.inputs["Scale"].default_value = (0.09, 0.09, 0.006)
    nt.links.new(tc.outputs["Object"], smap.inputs["Vector"])
    snz = nt.nodes.new("ShaderNodeTexNoise")
    snz.inputs["Scale"].default_value = 1.0
    snz.inputs["Detail"].default_value = 4.0
    nt.links.new(smap.outputs[0], snz.inputs["Vector"])
    srr = nt.nodes.new("ShaderNodeMapRange")
    srr.inputs["From Min"].default_value = 0.3
    srr.inputs["From Max"].default_value = 0.7
    srr.inputs["To Min"].default_value = 0.45
    srr.inputs["To Max"].default_value = 1.25
    nt.links.new(snz.outputs["Fac"], srr.inputs["Value"])
    streak = nt.nodes.new("ShaderNodeMix")
    streak.data_type = "RGBA"
    streak.blend_type = "MULTIPLY"
    streak.inputs["Factor"].default_value = 1.0
    nt.links.new(ramp.outputs["Color"], streak.inputs["A"])
    nt.links.new(srr.outputs[0], streak.inputs["B"])
    nt.links.new(streak.outputs["Result"], moss.inputs["A"])
    moss.inputs["B"].default_value = (0.10, 0.20, 0.07, 1)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(steep.outputs[0], mix.inputs["Factor"])
    nt.links.new(tex.outputs["Color"], mix.inputs["A"])
    nt.links.new(moss.outputs["Result"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    wrap_atmo(m, atmo)
    return m


def mat_water(depth_img, atmo):
    m = bpy.data.materials.new("map1_water")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.06
    bsdf.inputs["IOR"].default_value = 1.33
    tc, mp = map_uv_nodes(nt)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = depth_img
    tex.interpolation = "Cubic"
    tex.extension = "EXTEND"
    nt.links.new(mp.outputs[0], tex.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[0].color = (0.42, 0.74, 0.80, 1)
    cr.elements[1].position = 0.45
    cr.elements[1].color = (0.06, 0.30, 0.62, 1)
    e = cr.elements.new(0.12)
    e.color = (0.18, 0.55, 0.78, 1)
    nt.links.new(tex.outputs["Color"], ramp.inputs[0])
    # feine Wellen
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.35
    nz.inputs["Detail"].default_value = 3.0
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.08
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    wrap_atmo(m, atmo)
    return m


def mat_simple(name, rgb, rough=0.8, emit=None, atmo=None, alpha=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*emit[0], 1)
        b.inputs["Emission Strength"].default_value = emit[1]
    if alpha is not None:
        b.inputs["Alpha"].default_value = alpha
    if atmo is not None:
        wrap_atmo(m, atmo)
    return m


def mat_fall(atmo):
    m = bpy.data.materials.new("map1_waterfall")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.7
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.25, 0.25, 0.012)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 6.0
    nz.inputs["Detail"].default_value = 4.0
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (0.62, 0.80, 0.90, 1)
    ramp.color_ramp.elements[1].position = 0.7
    ramp.color_ramp.elements[1].color = (0.97, 0.99, 1.0, 1)
    nt.links.new(nz.outputs["Fac"], ramp.inputs[0])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.6
    # Kanten weich ausblenden, Schleier-Streifen
    uv = nt.nodes.new("ShaderNodeUVMap")
    sp = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uv.outputs[0], sp.inputs[0])
    edge = nt.nodes.new("ShaderNodeMath")
    edge.operation = "PINGPONG"
    edge.inputs[1].default_value = 0.5
    nt.links.new(sp.outputs[0], edge.inputs[0])
    er = nt.nodes.new("ShaderNodeMapRange")
    er.inputs["From Min"].default_value = 0.0
    er.inputs["From Max"].default_value = 0.22
    nt.links.new(edge.outputs[0], er.inputs["Value"])
    st = nt.nodes.new("ShaderNodeTexNoise")
    st.inputs["Scale"].default_value = 3.0
    mp2 = nt.nodes.new("ShaderNodeMapping")
    mp2.inputs["Scale"].default_value = (14.0, 0.6, 1.0)
    nt.links.new(uv.outputs[0], mp2.inputs["Vector"])
    nt.links.new(mp2.outputs[0], st.inputs["Vector"])
    sr = nt.nodes.new("ShaderNodeMapRange")
    sr.inputs["From Min"].default_value = 0.3
    sr.inputs["From Max"].default_value = 0.6
    sr.inputs["To Min"].default_value = 0.55
    nt.links.new(st.outputs["Fac"], sr.inputs["Value"])
    al = nt.nodes.new("ShaderNodeMath")
    al.operation = "MULTIPLY"
    nt.links.new(er.outputs[0], al.inputs[0])
    nt.links.new(sr.outputs[0], al.inputs[1])
    nt.links.new(al.outputs[0], b.inputs["Alpha"])
    wrap_atmo(m, atmo)
    return m


def mat_mist(atmo=None):
    """Gischt-/Nebelvolumen."""
    m = bpy.data.materials.new("map1_mist")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type == "BSDF_PRINCIPLED":
            nt.nodes.remove(n)
    out = nt.nodes["Material Output"]
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (0.95, 0.97, 1.0, 1)
    vol.inputs["Absorption Color"].default_value = (1.0, 1.0, 1.0, 1)
    vol.inputs["Anisotropy"].default_value = 0.35
    tc = nt.nodes.new("ShaderNodeTexCoord")
    grad = nt.nodes.new("ShaderNodeTexGradient")
    grad.gradient_type = "SPHERICAL"
    nt.links.new(tc.outputs["Object"], grad.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    nt.links.new(grad.outputs["Fac"], mul.inputs[0])
    nt.links.new(nz.outputs["Fac"], mul.inputs[1])
    mul2 = nt.nodes.new("ShaderNodeMath")
    mul2.operation = "MULTIPLY"
    mul2.inputs[1].default_value = 0.25
    nt.links.new(mul.outputs[0], mul2.inputs[0])
    nt.links.new(mul2.outputs[0], vol.inputs["Density"])
    vol.inputs["Emission Color"].default_value = (1.0, 0.98, 0.95, 1)
    nt.links.new(mul2.outputs[0], vol.inputs["Emission Strength"])
    nt.links.new(vol.outputs[0], out.inputs["Volume"])
    return m


def mat_fogbank(fog_img, hm_img):
    """Bodennebel als duennes Volumen ueber dem Gelaende (Dichte aus fog.png)."""
    m = bpy.data.materials.new("map1_fogbank")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type == "BSDF_PRINCIPLED":
            nt.nodes.remove(n)
    out = nt.nodes["Material Output"]
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (0.96, 0.97, 0.98, 1)
    vol.inputs["Absorption Color"].default_value = (1.0, 1.0, 1.0, 1)
    vol.inputs["Anisotropy"].default_value = 0.3
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    cmb = nt.nodes.new("ShaderNodeCombineXYZ")
    for i in (0, 1):
        mm = nt.nodes.new("ShaderNodeMath")
        mm.operation = "MULTIPLY_ADD"
        mm.inputs[1].default_value = 1.0 / (2 * T.MAP_HALF)
        mm.inputs[2].default_value = 0.5
        nt.links.new(sep.outputs[i], mm.inputs[0])
        nt.links.new(mm.outputs[0], cmb.inputs[i])
    ft = nt.nodes.new("ShaderNodeTexImage")
    ft.image = fog_img
    ft.interpolation = "Cubic"
    ft.extension = "EXTEND"
    nt.links.new(cmb.outputs[0], ft.inputs[0])
    ht = nt.nodes.new("ShaderNodeTexImage")
    ht.image = hm_img
    ht.extension = "EXTEND"
    nt.links.new(cmb.outputs[0], ht.inputs[0])
    above = nt.nodes.new("ShaderNodeMath")
    above.operation = "SUBTRACT"
    nt.links.new(sep.outputs[2], above.inputs[0])
    nt.links.new(ht.outputs[0], above.inputs[1])
    hf = nt.nodes.new("ShaderNodeMapRange")
    hf.inputs["From Min"].default_value = 6.0
    hf.inputs["From Max"].default_value = 45.0
    hf.inputs["To Min"].default_value = 1.0
    hf.inputs["To Max"].default_value = 0.0
    nt.links.new(above.outputs[0], hf.inputs["Value"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.004
    nz.inputs["Detail"].default_value = 4.0
    nt.links.new(geo.outputs["Position"], nz.inputs["Vector"])
    thr = nt.nodes.new("ShaderNodeMapRange")
    thr.inputs["From Min"].default_value = 0.42
    thr.inputs["From Max"].default_value = 0.68
    nt.links.new(nz.outputs["Fac"], thr.inputs["Value"])
    f2 = nt.nodes.new("ShaderNodeMapRange")
    f2.inputs["From Min"].default_value = 0.35
    f2.inputs["From Max"].default_value = 0.9
    nt.links.new(ft.outputs[0], f2.inputs["Value"])
    m1 = nt.nodes.new("ShaderNodeMath")
    m1.operation = "MULTIPLY"
    nt.links.new(f2.outputs[0], m1.inputs[0])
    nt.links.new(hf.outputs[0], m1.inputs[1])
    m2 = nt.nodes.new("ShaderNodeMath")
    m2.operation = "MULTIPLY"
    nt.links.new(m1.outputs[0], m2.inputs[0])
    nt.links.new(thr.outputs[0], m2.inputs[1])
    m3 = nt.nodes.new("ShaderNodeMath")
    m3.operation = "MULTIPLY"
    m3.name = "fog_density"
    m3.inputs[1].default_value = 0.012
    nt.links.new(m2.outputs[0], m3.inputs[0])
    nt.links.new(m3.outputs[0], vol.inputs["Density"])
    nt.links.new(vol.outputs[0], out.inputs["Volume"])
    return m


# =============================================================================================
# Baeume
# =============================================================================================
TREE_FILES = [
    ("t0_canopy_a", "tree_canopy_a_mid.glb"), ("t1_canopy_b", "tree_canopy_b_mid.glb"),
    ("t2_emergent", "tree_emergent_mid.glb"), ("t3_palm", "tree_palm_mid.glb"),
    ("t4_young", "tree_young_mid.glb"), ("t5_blossom", "tree_blossom_mid.glb"),
    ("t6_canopy_a_far", "tree_canopy_a_far.glb"), ("t7_canopy_b_far", "tree_canopy_b_far.glb"),
]


def import_glb(path, c, name=None):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        for cc in list(o.users_collection):
            cc.objects.unlink(o)
        c.objects.link(o)
    roots = [o for o in new if o.parent is None]
    return new, roots


def join_as(name, objs, c):
    """Fuegt importierte Teile zu einem Mesh-Objekt zusammen (Ursprung = Weltursprung)."""
    meshes = [o for o in objs if o.type == "MESH"]
    for o in objs:
        if o.type != "MESH":
            continue
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    # Transformationen anwenden (glTF-Wurzeln koennen gedreht sein)
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    for e in [x for x in objs if x.type != "MESH" and x.name in bpy.data.objects]:
        bpy.data.objects.remove(e)
    return o


def tint_materials(o, atmo, var=0.2):
    for slot in o.material_slots:
        m = slot.material
        if m is None or m.get("_tinted"):
            continue
        m["_tinted"] = True
        nt = m.node_tree
        bsdf = [n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"]
        if bsdf:
            b = bsdf[0]
            inp = b.inputs["Base Color"]
            if inp.links:
                src = inp.links[0].from_socket
                oi = nt.nodes.new("ShaderNodeObjectInfo")
                rmp = nt.nodes.new("ShaderNodeMapRange")
                rmp.inputs["To Min"].default_value = 0.38 - var * 0.6
                rmp.inputs["To Max"].default_value = 0.40 + var
                nt.links.new(oi.outputs["Random"], rmp.inputs["Value"])
                hsv = nt.nodes.new("ShaderNodeHueSaturation")
                hue = nt.nodes.new("ShaderNodeMapRange")
                hue.inputs["To Min"].default_value = 0.47
                hue.inputs["To Max"].default_value = 0.53
                nt.links.new(oi.outputs["Random"], hue.inputs["Value"])
                nt.links.new(hue.outputs[0], hsv.inputs["Hue"])
                nt.links.new(rmp.outputs[0], hsv.inputs["Value"])
                hsv.inputs["Saturation"].default_value = 1.5
                nt.links.new(src, hsv.inputs["Color"])
                nt.links.new(hsv.outputs["Color"], inp)
            b.inputs["Roughness"].default_value = 0.85
        wrap_atmo(m, atmo)


def build_tree_protos(atmo):
    c = coll("map1_tree_protos")
    protos = []
    for name, fn in TREE_FILES:
        new, roots = import_glb(os.path.join(ROOT, "assets", "models", "trees", fn), c)
        o = join_as(name, new, c)
        tint_materials(o, atmo)
        protos.append(o)
    # Hoehe/Breite messen
    info = {}
    for o in protos:
        bb = np.array([list(v) for v in o.bound_box])
        info[o.name] = dict(height=float(bb[:, 2].max()), width=float(max(np.ptp(bb[:, 0]), np.ptp(bb[:, 1]))))
    c.hide_render = True
    c.hide_viewport = True
    log("Baum-Modelle", {k: (round(v["height"], 1), round(v["width"], 1)) for k, v in info.items()})
    return c, info


def tree_points(G, info):
    """Kronendach als Punkte: dicht im Kessel, gross und lichter weit draussen."""
    rng = np.random.default_rng(T.SEED + 1000)
    b = G["biome_m"]
    path = G["mask_path"]
    dep = G["dep_m"]
    sl = G["slope_m"]
    cellm = G["cell_m"]
    nm = b.shape[0]
    H = G["H"]
    g = G["g"]
    pts = []
    for (lo, hi, sp, far) in ((0.0, 2100.0, T.TREE_SPACING_IN, False), (2100.0, 99999.0, T.TREE_SPACING_OUT, True)):
        xs = np.arange(-T.MAP_HALF + sp * 0.5, T.MAP_HALF, sp)
        X, Z = np.meshgrid(xs, xs)
        X = X + rng.uniform(-0.45, 0.45, X.shape) * sp
        Z = Z + rng.uniform(-0.45, 0.45, Z.shape) * sp
        cheb = np.maximum(np.abs(X), np.abs(Z))
        sel = (cheb >= lo) & (cheb < hi) & (np.abs(X) < T.MAP_HALF - 4) & (np.abs(Z) < T.MAP_HALF - 4)
        X = X[sel]
        Z = Z[sel]
        i = np.clip(np.round((X + T.MAP_HALF) / cellm).astype(int), 0, nm - 1)
        j = np.clip(np.round((Z + T.MAP_HALF) / cellm).astype(int), 0, nm - 1)
        bb = b[j, i]
        sand = G["mask_sand"]
        ok = (bb <= 3) & (path[j, i] < 0.3) & (dep[j, i] < 0.25) & (sl[j, i] < 46.0) & (sand[j, i] < 0.4)
        # Lagerlichtung, Dorf und deren Rand frei
        X, Z, bb = X[ok], Z[ok], bb[ok]
        y = T.bilinear(H, g, X, Z)
        u = rng.random(len(X))
        var = np.zeros(len(X), np.int32)
        if far:
            var[:] = np.where(u < 0.3, 6, 7)
            scale = rng.uniform(1.25, 1.6, len(X))
        else:
            var[:] = np.where(u < 0.46, 0, 1)
            var[(bb == 0) & (u > 0.93)] = 2
            var[(bb == 0) & (u > 0.985)] = 5
            var[(bb == 1) & (u > 0.70)] = 3
            var[(bb == 2) & (u > 0.25)] = 3
            var[(bb == 3) & (u > 0.55)] = 4
            scale = rng.uniform(1.0, 1.4, len(X))
            scale[bb == 3] *= 0.85
            scale[var == 2] *= 1.25
        # tiefer setzen, damit kein Stamm am Hang schwebt
        y = y - (3.0 if far else 1.5)
        rot = rng.uniform(0, 2 * math.pi, len(X))
        pts.append((X, Z, y, var, scale, rot))
    X = np.concatenate([p[0] for p in pts])
    Z = np.concatenate([p[1] for p in pts])
    y = np.concatenate([p[2] for p in pts])
    var = np.concatenate([p[3] for p in pts])
    scale = np.concatenate([p[4] for p in pts])
    rot = np.concatenate([p[5] for p in pts])
    return X, Z, y, var, scale, rot


def build_forest(G, protos_coll, info, c):
    X, Z, y, var, scale, rot = tree_points(G, info)
    log("Baum-Instanzen", len(X))
    # Zielgroesse: Kronenbreite ~ 15 m (Spiel-Baeume sind je nach Modell unterschiedlich breit)
    names = [n for n, _ in TREE_FILES]
    base = np.array([19.0 / max(info[n]["width"], 1.0) for n in names])
    base[names.index("t2_emergent")] = 24.0 / max(info["t2_emergent"]["width"], 1.0)
    base[names.index("t3_palm")] = 9.0 / max(info["t3_palm"]["width"], 1.0)
    base[names.index("t4_young")] = 1.6
    s = scale * base[var]
    return make_instancer("map1_forest", protos_coll, X, Z, y, var, s, rot, c)


def make_instancer(name, protos_coll, X, Z, y, var, s, rot, c):
    me = bpy.data.meshes.new(name + "_points")
    co = np.stack([X, -Z, y], -1).astype(np.float32)
    me.vertices.add(len(co))
    me.vertices.foreach_set("co", co.ravel())
    a = me.attributes.new("variant", "INT", "POINT")
    a.data.foreach_set("value", var.astype(np.int32))
    a = me.attributes.new("tscale", "FLOAT", "POINT")
    a.data.foreach_set("value", s.astype(np.float32))
    a = me.attributes.new("trot", "FLOAT", "POINT")
    a.data.foreach_set("value", rot.astype(np.float32))
    me.update()
    o = obj(name, me, c)
    ng = bpy.data.node_groups.new(name + "_gn", "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N = ng.nodes
    L = ng.links
    gi = N.new("NodeGroupInput")
    go = N.new("NodeGroupOutput")
    ci = N.new("GeometryNodeCollectionInfo")
    ci.inputs["Collection"].default_value = protos_coll
    ci.inputs["Separate Children"].default_value = True
    ci.inputs["Reset Children"].default_value = True
    iop = N.new("GeometryNodeInstanceOnPoints")
    iop.inputs["Pick Instance"].default_value = True
    na_v = N.new("GeometryNodeInputNamedAttribute")
    na_v.data_type = "INT"
    na_v.inputs["Name"].default_value = "variant"
    na_s = N.new("GeometryNodeInputNamedAttribute")
    na_s.data_type = "FLOAT"
    na_s.inputs["Name"].default_value = "tscale"
    na_r = N.new("GeometryNodeInputNamedAttribute")
    na_r.data_type = "FLOAT"
    na_r.inputs["Name"].default_value = "trot"
    cxyz = N.new("ShaderNodeCombineXYZ")
    L.new(na_r.outputs["Attribute"], cxyz.inputs["Z"])
    L.new(gi.outputs[0], iop.inputs["Points"])
    L.new(ci.outputs[0], iop.inputs["Instance"])
    L.new(na_v.outputs["Attribute"], iop.inputs["Instance Index"])
    L.new(cxyz.outputs[0], iop.inputs["Rotation"])
    L.new(na_s.outputs["Attribute"], iop.inputs["Scale"])
    L.new(iop.outputs[0], go.inputs[0])
    mod = o.modifiers.new("inst", "NODES")
    mod.node_group = ng
    return o


UNDER_FILES = [("u0_monstera", "monstera_clump.glb"), ("u1_heliconia", "heliconia.glb"),
               ("u2_banana", "banana_plant.glb"), ("u3_bamboo", "bamboo_group.glb"),
               ("u4_fig", "strangler_fig.glb")]


def build_understory(G, atmo, c):
    """Unterholz an Waldraendern (Ufer, Lichtung, Pfad): nur fuer die Vorschau auf Augenhoehe."""
    pc = coll("map1_under_protos")
    for name, fn in UNDER_FILES:
        new, roots = import_glb(os.path.join(ROOT, "assets", "models", "nature", fn), pc)
        o = join_as(name, new, pc)
        tint_materials(o, atmo, var=0.12)
    pc.hide_render = True
    pc.hide_viewport = True
    b = G["biome_m"]
    forest = (b <= 3) & (G["mask_path"] < 0.3) & (G["dep_m"] <= 0) & (G["mask_sand"] < 0.4)
    near = T.blur((~forest).astype(np.float32), 3, 1) > 0.03
    cand = forest & near
    Xm, Zm = G["XZm"]
    cm = G["cell_m"]
    j, i = np.nonzero(cand)
    r = np.hypot(-T.MAP_HALF + i * cm, -T.MAP_HALF + j * cm)
    keep = r < 2600
    j, i = j[keep], i[keep]
    rng = np.random.default_rng(T.SEED + 2000)
    reps = 2
    j = np.repeat(j, reps)
    i = np.repeat(i, reps)
    X = -T.MAP_HALF + i * cm + rng.uniform(-2, 2, len(i))
    Z = -T.MAP_HALF + j * cm + rng.uniform(-2, 2, len(j))
    y = T.bilinear(G["H"], G["g"], X, Z) - 0.2
    u = rng.random(len(X))
    var = np.where(u < 0.42, 0, np.where(u < 0.68, 1, np.where(u < 0.92, 2, np.where(u < 0.97, 3, 4)))).astype(np.int32)
    sc = rng.uniform(1.3, 2.1, len(X))
    sc[var == 3] = rng.uniform(0.8, 1.1, (var == 3).sum())
    sc[var == 4] = rng.uniform(0.9, 1.2, (var == 4).sum())
    rot = rng.uniform(0, 2 * math.pi, len(X))
    log("Unterholz", len(X))
    return make_instancer("map1_understory", pc, X, Z, y, var, sc, rot, c)


# =============================================================================================
# Wasser, Faelle, Platzhalter
# =============================================================================================
def build_water(G, c, wmat):
    k = T._sub(G)
    WL = G["WL"][::k, ::k]
    dep = G["dep_m"]
    wet = dep > 0
    # Spiegel in trockene Nachbarn fortsetzen (Ufer-Saum)
    lv = np.where(wet, np.nan_to_num(WL, nan=T.WATER_LEVEL), -1e9).astype(np.float32)
    lvf = lv.copy()
    for _ in range(2):
        for dj, di in T.NB:
            lvf = np.maximum(lvf, T.shift(lvf, dj, di))
    lvf = np.where(lvf < -1e8, T.WATER_LEVEL, lvf)
    lvf = np.where(wet, lv, lvf)
    any_wet = wet[:-1, :-1] | wet[1:, :-1] | wet[:-1, 1:] | wet[1:, 1:]
    me = grid_mesh("map1_water", lvf + 0.0, G["cell_m"], -T.MAP_HALF, -T.MAP_HALF, mask_faces=any_wet)
    o = obj("map1_water", me, c)
    o.data.materials.append(wmat)
    return o


def build_falls(G, c, fmat, mist):
    f = G["feats"]
    out = []
    items = []
    for fa in f["tepui_streams"]["falls"]:
        items.append((fa["top_p"], fa["bottom_p"], fa["top"], fa["bottom"], fa["width"], fa["name"], fa["pool"]["c"]))
    for i, fa in enumerate(f["tributary"]["falls"]):
        items.append((fa["p"] - fa["t"] * 1.0, fa["p"] + fa["t"] * 2.5, fa["top"], fa["bottom"], fa["width"],
                      "gorge_%d" % (i + 1), fa["p"] + fa["t"] * 4.0))
    for (a, b, ytop, ybot, w, name, pool) in items:
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        d = b - a
        d = d / (np.linalg.norm(d) + 1e-9)
        nrm = np.array([-d[1], d[0]])
        # Band: oben an der Kante, leicht nach aussen gebogen, unten ins Becken
        rows = 24
        verts = []
        faces = []
        for r in range(rows + 1):
            t = r / rows
            yy = ytop + (ybot - ytop) * t
            push = 3.0 + (np.linalg.norm(np.asarray(b) - np.asarray(a))) * (t ** 1.6)
            p = a + d * min(push, np.linalg.norm(b - a) + 3.0)
            ww = w * (1.0 + 0.6 * t)
            for sgn in (-1, 1):
                q = p + nrm * sgn * ww * 0.5
                verts.append(bl(q[0], q[1], yy + 0.6))
        for r in range(rows):
            i0 = 2 * r
            faces.append((i0, i0 + 1, i0 + 3, i0 + 2))
        me = bpy.data.meshes.new("fall_" + name)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        uvl = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                uvl.data[li].uv = (float(vi % 2), 1.0 - (vi // 2) / rows)
        me.update()
        o = obj("fall_" + name, me, c)
        o.data.materials.append(fmat)
        out.append(o)
        # Gischt
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0)
        m = bpy.context.active_object
        for cc in list(m.users_collection):
            cc.objects.unlink(m)
        c.objects.link(m)
        big = w > 10
        rr = 70.0 if big else (30.0 if w > 6 else 14.0)
        m.location = bl(pool[0], pool[1], ybot + rr * 0.35)
        m.scale = (rr, rr, rr * 0.6)
        m.name = "mist_" + name
        m.data.materials.append(mist)
    return out


def box(c, name, x, z, y, sx, sz, sy, rot, mat):
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    o = bpy.context.active_object
    for cc in list(o.users_collection):
        cc.objects.unlink(o)
    c.objects.link(o)
    o.name = name
    o.scale = (sx, sz, sy)
    o.rotation_euler = (0, 0, rot)
    o.location = bl(x, z, y + sy * 0.5)
    o.data.materials.append(mat)
    return o


def place_glb(c, path, x, z, y, yaw, cache):
    if path not in cache:
        pc = coll("map1_prop_protos")
        pc.hide_render = True
        pc.hide_viewport = True
        new, roots = import_glb(path, pc)
        o = join_as(os.path.basename(path)[:-4], new, pc)
        cache[path] = o
    src = cache[path]
    inst = bpy.data.objects.new(src.name + "_inst", src.data)
    c.objects.link(inst)
    inst.location = bl(x, z, y)
    inst.rotation_euler = (0, 0, yaw)
    return inst


def build_props(G, c, atmo):
    """Platzhalter fuer Lager und Dorf (nur Vorschau; im Spiel setzt der Code die Gebaeude)."""
    f = G["feats"]
    H = G["H"]
    g = G["g"]
    cache = {}
    wood = mat_simple("map1_wood", (0.42, 0.30, 0.19), 0.8, atmo=atmo)
    jet = f["jetty"]
    za, zb = float(jet["a"][1]), float(jet["b"][1])
    L = abs(za - zb)
    box(c, "jetty_deck", 0.0, 0.5 * (za + zb), T.WATER_LEVEL + 0.9, 4.0, L, 0.35, 0.0, wood)
    for k in range(int(L // 4) + 1):
        zz = za - k * 4.0
        for sx in (-1.8, 1.8):
            box(c, "jetty_post", sx, zz, T.WATER_LEVEL - 3.0, 0.35, 0.35, 4.3, 0.0, wood)
    lan = f["village_landing"]
    a, b = lan["a"], lan["b"]
    d = b - a
    yaw = math.atan2(-d[1], d[0])
    mid = 0.5 * (a + b)
    box(c, "village_landing", mid[0], mid[1], T.WATER_LEVEL + 0.9, float(np.linalg.norm(d)), 3.5, 0.35, yaw, wood)
    # Lager: Container, Hubschrauberlandeplatz, Baubuero, Turm
    cols = [(0.71, 0.22, 0.18), (0.18, 0.36, 0.54), (0.25, 0.49, 0.35), (0.80, 0.55, 0.18)]
    for i, (x, z, r) in enumerate([(-24.0, -14.0, 0.0), (-24.0, -8.5, 0.0), (-24.0, -11.2, 0.0), (-12.0, 16.0, 1.571)]):
        m = mat_simple("container_%d" % i, cols[i % 4], 0.6, atmo=atmo)
        yy = 2.6 if i == 2 else 0.0
        box(c, "container_%d" % i, x, z if i != 2 else -11.2, yy, 6.1, 2.45, 2.6, r, m)
    mdl = os.path.join(ROOT, "assets", "models")
    place_glb(c, os.path.join(mdl, "buildings", "helipad.glb"), 14.0, 8.0, 0.02, 0.0, cache)
    place_glb(c, os.path.join(mdl, "interiors", "site_office_open.glb"), -4.0, -14.0, 0.0, 0.0, cache)
    place_glb(c, os.path.join(mdl, "interiors", "watchtower_climb.glb"), 24.0, -18.0, 0.0, math.radians(20), cache)
    # Dorf: Haeuser entlang der Gassen
    vil = f["village"]
    houses = ["oldtown_house_%02d.glb" % i for i in range(1, 11)] + ["oldtown_house_san_01.glb", "oldtown_house_san_02.glb"]
    rng = np.random.default_rng(T.SEED + 77)
    placed = []
    lanes = [k for k in f["paths"] if k.startswith("lane_")]
    pathm = G["mask_path"]
    cellm = G["cell_m"]
    for ln in lanes:
        p = f["paths"][ln]["p"]
        cl = T.cumlen(p)
        for s_ in np.arange(6.0, cl[-1] - 4.0, 11.0):
            i = int(np.searchsorted(cl, s_))
            i = min(i, len(p) - 2)
            t = p[i + 1] - p[i]
            t = t / (np.linalg.norm(t) + 1e-9)
            n = np.array([-t[1], t[0]])
            for sgn in (-1, 1):
                if ln == "lane_promenade" and sgn * np.dot(n, vil["inland"]) < 0:
                    continue
                q = p[i] + n * sgn * (7.5 + rng.uniform(0, 1.5))
                u, v = T.village_uv(q[0], q[1], vil)
                if abs(u) > 88 or v < 4 or v > 118:
                    continue
                if any(np.hypot(q[0] - x, q[1] - z) < 9.0 for x, z in placed):
                    continue
                jj = int(round((q[1] + T.MAP_HALF) / cellm))
                ii = int(round((q[0] + T.MAP_HALF) / cellm))
                if pathm[max(jj - 1, 0):jj + 2, max(ii - 1, 0):ii + 2].max() > 0.5:
                    continue
                y = float(T.bilinear(H, g, q[0], q[1])) - 0.3
                yaw = math.atan2(sgn * n[1], -sgn * n[0]) + math.pi * 0.5
                fn = houses[int(rng.integers(len(houses)))]
                place_glb(c, os.path.join(mdl, "oldtown", fn), q[0], q[1], y, yaw, cache)
                placed.append((q[0], q[1]))
    pl = T.village_world(vil, 10.0, 56.0)
    place_glb(c, os.path.join(mdl, "oldtown", "oldtown_fountain.glb"), pl[0], pl[1],
              float(T.bilinear(H, g, pl[0], pl[1])), 0.0, cache)
    ch = T.village_world(vil, 10.0, 78.0)
    place_glb(c, os.path.join(mdl, "oldtown", "oldtown_chapel.glb"), ch[0], ch[1],
              float(T.bilinear(H, g, ch[0], ch[1])) - 0.3, math.atan2(-vil["inland"][1], vil["inland"][0]) - math.pi * 0.5, cache)
    log("Dorf-Haeuser", len(placed))
    # Felsnadeln: Karst-Modelle aus dem Dschungel-Kit auf die Gelaende-Nadeln setzen (wie spaeter im Spiel)
    for sp in T.SPIRES:
        name, sx, sz, R, Hs = sp
        gref = float(f[name]["gref"])
        model = "karst_needle_40.glb" if Hs >= 50 else "karst_needle_25.glb"
        inst = place_glb(c, os.path.join(mdl, "nature", model), sx, sz, gref - 2.0, (zlib.crc32(name.encode()) % 628) / 100.0, cache)
        hh = 42.96 if Hs >= 50 else 26.99
        ww = 18.5 if Hs >= 50 else 15.3
        sxy = (2.1 * R) / ww
        inst.scale = (sxy, sxy, (Hs + 6.0) / hh)
    for o in cache.values():
        for slot in o.material_slots:
            if slot.material and not slot.material.get("_atmo"):
                slot.material["_atmo"] = True
                wrap_atmo(slot.material, atmo)


# =============================================================================================
# Licht, Kameras, Render
# =============================================================================================
def setup_world(sun_elev=24.0, sun_az=70.0):
    sc = bpy.context.scene
    w = bpy.data.worlds.new("map1_sky")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    sky = nt.nodes.new("ShaderNodeTexSky")
    items = [it.identifier for it in sky.bl_rna.properties["sky_type"].enum_items]
    for pref in ("MULTIPLE_SCATTERING", "NISHITA", "SINGLE_SCATTERING", "HOSEK_WILKIE", "PREETHAM"):
        if pref in items:
            sky.sky_type = pref
            break
    try:
        sky.sun_elevation = math.radians(sun_elev)
        sky.sun_rotation = math.radians(sun_az)
        sky.altitude = 400.0
        sky.air_density = 1.4
        sky.dust_density = 3.0
        sky.sun_disc = False
    except Exception:
        pass
    nt.links.new(sky.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.2
    sun_d = bpy.data.lights.new("map1_sun", "SUN")
    sun_d.energy = 6.0
    sun_d.angle = math.radians(1.2)
    sun_d.color = (1.0, 0.80, 0.58)
    sun = bpy.data.objects.new("map1_sun", sun_d)
    sc.collection.objects.link(sun)
    set_sun(sun, sky, sun_elev, sun_az)
    return sun, sky


def set_sun(sun, sky, elev, az):
    # az: Grad, 0 = +X (Osten), gegen den Uhrzeigersinn in Blender-Draufsicht
    el = math.radians(elev)
    a = math.radians(az)
    d = Vector((math.cos(el) * math.cos(a), math.cos(el) * math.sin(a), math.sin(el)))
    sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    try:
        sky.sun_elevation = el
        sky.sun_rotation = a - math.pi * 0.5
    except Exception:
        pass


def setup_render(sc):
    sc.render.engine = "CYCLES"
    cy = sc.cycles
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for dt in ("HIP", "OPTIX", "CUDA", "ONEAPI", "METAL"):
            try:
                prefs.compute_device_type = dt
            except TypeError:
                continue
            prefs.get_devices()
            devs = [d for d in prefs.devices if d.type == dt]
            if devs:
                for d in prefs.devices:
                    d.use = d.type == dt
                cy.device = "GPU"
                log("Render-Geraet", dt, [d.name for d in devs])
                break
    except Exception as e:  # noqa: BLE001
        log("GPU nicht verfuegbar:", e)
    cy.samples = SAMPLES
    cy.use_denoising = True
    cy.max_bounces = 4
    cy.diffuse_bounces = 2
    cy.glossy_bounces = 2
    cy.transmission_bounces = 2
    cy.volume_bounces = 0
    cy.volume_step_rate = 4.0
    cy.use_adaptive_sampling = True
    sc.render.resolution_x, sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGB"
    sc.render.image_settings.color_depth = "8"
    vs = sc.view_settings
    for vt in ("AgX", "Filmic", "Standard"):
        try:
            vs.view_transform = vt
            break
        except TypeError:
            continue
    for lk in ("AgX - Punchy", "AgX - Medium High Contrast", "Medium High Contrast", "None"):
        try:
            vs.look = lk
            break
        except TypeError:
            continue
    vs.exposure = 0.1
    log("Farbraum", vs.view_transform, vs.look)
    sc.render.film_transparent = False


def camera(name, loc, target, lens=28.0, ortho=None):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.clip_start = 0.5
    cd.clip_end = 20000.0
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    co = bpy.data.objects.new(name, cd)
    bpy.context.scene.collection.objects.link(co)
    co.location = loc
    d = (target - loc)
    co.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return co


def views(G):
    f = G["feats"]
    H = G["H"]
    g = G["g"]

    def hy(x, z):
        return float(T.bilinear(H, g, x, z))

    jet = f["jetty"]
    jz = float(jet["b"][1]) + 4.0
    eye = T.WATER_LEVEL + 0.9 + 1.7
    t0 = T.TEPUI[0]
    top0 = f[t0["name"]]["top"]
    vil = f["village"]
    vc = T.village_world(vil, 0.0, 50.0)
    rv = G["rv"]
    boat = T.river_point(rv, vil["s"] - 120.0) - vil["inland"] * 12.0
    fall0 = f["tepui_streams"]["falls"][0]
    V = {}
    V["steg_nord"] = dict(loc=bl(0.0, jz, eye), tgt=bl(-330.0, -640.0, 40.0), lens=26.0, sun=(22.0, 200.0))
    V["steg_ost"] = dict(loc=bl(0.0, jz - 6.0, eye), tgt=bl(t0["c"][0], t0["c"][1] - 120.0, top0 * 0.6), lens=34.0, sun=(20.0, 150.0))
    V["steg_west"] = dict(loc=bl(0.0, jz, eye), tgt=bl(vc[0], vc[1], 8.0), lens=30.0, sun=(18.0, 120.0))
    V["steg_sued"] = dict(loc=bl(-2.0, jz, eye + 1.0), tgt=bl(10.0, 200.0, 10.0), lens=24.0, sun=(24.0, 100.0))
    V["dorf_vom_fluss"] = dict(loc=bl(boat[0], boat[1], T.WATER_LEVEL + 3.5), tgt=bl(vc[0], vc[1], 9.0), lens=32.0, sun=(24.0, -60.0))
    V["aussichtsturm"] = dict(loc=bl(24.0, -18.0, 48.0), tgt=bl(800.0, -150.0, 70.0), lens=26.0, sun=(24.0, -100.0))
    V["heli_150"] = dict(loc=bl(260.0, -330.0, 150.0), tgt=bl(fall0["pool"]["c"][0] + 60.0, fall0["pool"]["c"][1] + 40.0, 120.0), lens=28.0, sun=(24.0, 140.0))
    V["flugzeug_800"] = dict(loc=bl(950.0, 2250.0, 850.0), tgt=bl(-600.0, -700.0, 120.0), lens=24.0, sun=(24.0, -40.0))
    V["keyart"] = dict(loc=bl(-1250.0, -620.0, 430.0), tgt=bl(380.0, 60.0, 40.0), lens=30.0, sun=(14.0, -20.0))
    V["draufsicht"] = dict(loc=bl(0.0, 0.0, 3000.0), tgt=bl(0.0, 0.0, 0.0), ortho=3400.0, sun=(55.0, 135.0))
    return V


def build_overlay(G, c):
    """Spielflaechen und Wege als leuchtende Linien und Beschriftungen fuer die Draufsicht."""
    f = G["feats"]
    red = mat_simple("ov_red", (1, 0.15, 0.1), 0.5, emit=((1.0, 0.15, 0.1), 6.0))
    yel = mat_simple("ov_yel", (1, 0.85, 0.1), 0.5, emit=((1.0, 0.85, 0.1), 5.0))
    wht = mat_simple("ov_wht", (1, 1, 1), 0.5, emit=((1, 1, 1), 5.0))
    cya = mat_simple("ov_cya", (0.2, 0.9, 1), 0.5, emit=((0.2, 0.9, 1.0), 5.0))
    Z = 1500.0

    def poly(name, pts, mat, w=6.0, closed=False):
        cu = bpy.data.curves.new(name, "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = w * 0.5
        sp = cu.splines.new("POLY")
        sp.points.add(len(pts) - 1)
        for i, (x, z) in enumerate(pts):
            sp.points[i].co = (float(x), -float(z), Z, 1.0)
        sp.use_cyclic_u = closed
        o = obj(name, cu, c)
        o.data.materials.append(mat)
        return o

    def rect(name, r, mat):
        x0, z0, x1, z1 = r
        poly(name, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], mat, closed=True)

    def label(text, x, z, mat, size=42.0):
        cu = bpy.data.curves.new("lbl_" + text, "FONT")
        cu.body = text
        cu.size = size
        cu.align_x = "CENTER"
        o = obj("lbl_" + text, cu, c)
        o.location = (float(x), -float(z), Z + 5)
        o.data.materials.append(mat)

    rect("ov_camp", T.CAMP_RECT, red)
    rect("ov_bauland", T.BAULAND_RECT, red)
    rect("ov_runway", T.RUNWAY_RECT, red)
    circ = [(T.RESERVE_RADIUS * math.cos(a), T.RESERVE_RADIUS * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 96, endpoint=False)]
    poly("ov_reserve", circ, red, closed=True)
    vil = f["village"]
    cs = [T.village_world(vil, u, v) for (u, v) in ((-90, 0), (90, 0), (90, T.VILLAGE_SIZE[1]), (-90, T.VILLAGE_SIZE[1]))]
    poly("ov_village", cs, red, closed=True)
    for name, pth in f["paths"].items():
        poly("ov_" + name, pth["p"][::3], yel if pth.get("reserve") else wht, w=5.0 if pth.get("reserve") else 4.0)
    for k, tr in f.get("trails", {}).items():
        poly("ov_" + k, tr, cya, w=3.0)
    label("Basislager", 0, -60, wht, 36)
    label("Werksflaeche", 160, 110, wht, 30)
    label("Reserve", -150, -10 + 150, wht, 30)
    label("Piste", -120, 245, wht, 30)
    vc = T.village_world(vil, 0.0, 150.0)
    label("Dorf", vc[0], vc[1], wht)
    label("Tepui", T.TEPUI[0]["c"][0], T.TEPUI[0]["c"][1], wht)
    tr = f["tributary"]["p"]
    label("Schlucht", tr[len(tr) // 2][0] + 140, tr[len(tr) // 2][1], wht)
    label("Lagune", T.OXBOW["c"][0], T.OXBOW["c"][1] - 190, wht, 34)
    label("Felsnadeln", -560, -760, wht, 34)
    label("Felsnadeln", -380, 640, wht, 34)
    label("Furt", f["ford"]["a"][0], f["ford"]["a"][1] - 40, wht, 30)
    label("Aussichtshuegel", T.LOOKOUT_HILL[0][0], T.LOOKOUT_HILL[0][1] + 60, wht, 30)
    label("N", 0, -1600, wht, 60)


def run(G, stages):
    t_start = time.time()
    reset()
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    root = coll("map1")
    c_terr = coll("map1_terrain", root)
    c_water = coll("map1_water", root)
    c_forest = coll("map1_forest", root)
    c_props = coll("map1_props", root)
    c_ov = coll("map1_overlay", root)
    # Daten-Bilder
    fog_img = img_data("map1_fog", G["fog"].astype(np.float32))
    k = T._sub(G)
    hm_img = img_data("map1_height_4m", G["Hm"].astype(np.float32))
    dep_img = img_data("map1_depth", np.clip(G["dep_m"] / 12.0, 0, 1).astype(np.float32))
    atmo = atmo_group(fog_img, hm_img)
    alb = img_from("map1_albedo", terrain_albedo(G))
    tmat = mat_terrain(alb, atmo)
    wmat = mat_water(dep_img, atmo)
    log("Gelaende-Mesh")
    me = grid_mesh("map1_terrain", G["Hm"].astype(np.float32), G["cell_m"], -T.MAP_HALF, -T.MAP_HALF)
    ot = obj("map1_terrain", me, c_terr)
    ot.data.materials.append(tmat)
    build_water(G, c_water, wmat)
    build_falls(G, c_water, mat_fall(atmo), mat_mist())
    # Bodennebel-Volumen
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    fb = bpy.context.active_object
    for cc in list(fb.users_collection):
        cc.objects.unlink(fb)
    c_water.objects.link(fb)
    fb.name = "map1_fogbank"
    fb.scale = (2 * T.MAP_HALF - 10, 2 * T.MAP_HALF - 10, 520.0)
    fb.location = (0, 0, 250.0)
    fb.data.materials.append(mat_fogbank(fog_img, hm_img))
    fb.visible_shadow = False
    log("Baeume")
    protos, info = build_tree_protos(atmo)
    build_forest(G, protos, info, c_forest)
    build_understory(G, atmo, c_forest)
    log("Platzhalter")
    build_props(G, c_props, atmo)
    build_overlay(G, c_ov)
    c_ov.hide_render = True
    setup_render(sc)
    sun, sky = setup_world()
    V = views(G)
    cams = {}
    for name, v in V.items():
        cams[name] = camera("cam_" + name, v["loc"], v["tgt"], v.get("lens", 28.0), v.get("ortho"))
    if "preview" in stages:
        want = [x for x in VIEWS_ENV.split(",") if x] or list(V.keys())
        os.makedirs(T.ART_DIR, exist_ok=True)
        fbm = fb.active_material.node_tree.nodes["fog_density"]
        for name in want:
            v = V[name]
            set_sun(sun, sky, *v["sun"])
            sc.camera = cams[name]
            top = name == "draufsicht"
            for o in bpy.data.objects:
                if o.name.startswith("watchtower_climb_inst"):
                    o.hide_render = name == "aussichtsturm"
            c_ov.hide_render = not top
            fb.hide_render = top
            atmo.nodes["k_haze"].inputs[1].default_value = 0.00002 if top else (0.00009 if name not in ("flugzeug_800", "keyart") else 0.00005)
            atmo.nodes["k_fog"].inputs[1].default_value = 0.0
            fbm.inputs[1].default_value = 0.0 if name == "dorf_vom_fluss" else 0.004 if name not in ("flugzeug_800", "keyart", "heli_150") else 0.035
            sc.render.filepath = os.path.join(T.ART_DIR, "preview_map1_%s.png" % name)
            t1 = time.time()
            bpy.ops.render.render(write_still=True)
            log("Render", name, "%.0fs" % (time.time() - t1))
    if "blend" in stages:
        os.makedirs(SRC_DIR, exist_ok=True)
        with open(os.path.join(SRC_DIR, ".gdignore"), "w") as fh:
            fh.write("")
        # Gelaende im .blend auf 8 m verkleinern (Groesse); der Generator baut 4 m neu
        Hl = G["Hm"][::2, ::2].astype(np.float32)
        me8 = grid_mesh("map1_terrain_8m", Hl, G["cell_m"] * 2, -T.MAP_HALF, -T.MAP_HALF)
        me8.materials.append(tmat)
        old = ot.data
        ot.data = me8
        bpy.data.meshes.remove(old)
        path = os.path.join(SRC_DIR, "map1.blend")
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
        log("Blend gespeichert", path, "%.1f MB" % (os.path.getsize(path) / 1e6))
    log("Szene fertig in %.0fs" % (time.time() - t_start))
