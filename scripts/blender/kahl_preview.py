"""Vorschau-Renderer fuer die KAHLSCHLAG-Generatoren: Panels rendern und untereinander zusammensetzen."""

import math
import os

import bpy
from mathutils import Vector

BG = (0.93, 0.95, 0.91)


def _label_mat():
    m = bpy.data.materials.get('preview_label')
    if m is None:
        m = bpy.data.materials.new('preview_label')
        m.diffuse_color = (0.15, 0.17, 0.15, 1)
        try:
            m.use_nodes = True
        except Exception:
            pass
        b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        b.inputs['Base Color'].default_value = (0.05, 0.06, 0.05, 1)
        b.inputs['Roughness'].default_value = 1.0
    return m


def add_label(text, loc, size):
    cu = bpy.data.curves.new('lbl_' + text, 'FONT')
    cu.body = text
    cu.size = size
    cu.align_x = 'CENTER'
    ob = bpy.data.objects.new('lbl_' + text, cu)
    ob.location = loc
    ob.rotation_euler = (math.radians(90), 0, 0)
    ob.data.materials.append(_label_mat())
    bpy.context.scene.collection.objects.link(ob)
    return ob


def setup_scene(res_x, res_y):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'TEXTURE'
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    sh.show_cavity = True
    sh.cavity_type = 'WORLD'
    sh.show_object_outline = True
    sh.object_outline_color = (0.12, 0.13, 0.12)
    sc.display.render_aa = '8'
    sc.render.resolution_x = res_x
    sc.render.resolution_y = res_y
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    try:
        sc.eevee.taa_render_samples = 16
    except Exception:
        pass
    sc.render.image_settings.file_format = 'PNG'
    try:
        sc.view_settings.view_transform = 'Standard'
        sc.view_settings.look = 'None'
    except Exception:
        pass
    w = sc.world or bpy.data.worlds.new('World')
    sc.world = w
    w.color = BG
    try:
        w.use_nodes = True
    except Exception:
        pass
    bgn = next((n for n in w.node_tree.nodes if n.type == 'BACKGROUND'), None)
    if bgn:
        bgn.inputs['Color'].default_value = (*BG, 1)
        bgn.inputs['Strength'].default_value = 1.0
    sun = bpy.data.objects.get('preview_sun')
    if sun is None:
        ld = bpy.data.lights.new('preview_sun', 'SUN')
        ld.energy = 3.2
        sun = bpy.data.objects.new('preview_sun', ld)
        sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    try:
        sun.data.angle = math.radians(8)
    except Exception:
        pass
    cam = bpy.data.objects.get('preview_cam')
    if cam is None:
        cd = bpy.data.cameras.new('preview_cam')
        cam = bpy.data.objects.new('preview_cam', cd)
        sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    sc.camera = cam
    return cam


def render_panel(cam, center, ortho_w, res, path, elev_deg=12, yaw_deg=0):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    el, yw = math.radians(elev_deg), math.radians(yaw_deg)
    d = Vector((math.sin(yw) * math.cos(el), -math.cos(yw) * math.cos(el), math.sin(el)))
    cam.location = Vector(center) + d * 300
    cam.rotation_euler = (math.radians(90) - el, 0, yw)
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.data.ortho_scale = ortho_w
    cam.data.clip_end = 1000
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def stitch_vertical(paths, out_path, max_width=1600):
    import numpy as np
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        w, h = im.size
        a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
        imgs.append(a)
        bpy.data.images.remove(im)
    W = max(a.shape[1] for a in imgs)
    H = sum(a.shape[0] for a in imgs)
    canvas = np.ones((H, W, 4), dtype=np.float32)
    canvas[..., :3] = BG
    y = H
    for a in imgs:  # Blender-Pixel beginnen unten -> erstes Bild oben
        h, w = a.shape[:2]
        y -= h
        x = (W - w) // 2
        canvas[y:y + h, x:x + w] = a
    out = bpy.data.images.new('preview_out', W, H, alpha=False)
    out.pixels[:] = canvas.ravel()
    if W > max_width:
        out.scale(max_width, int(H * max_width / W))
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)
    for p in paths:
        try:
            os.remove(p)
        except OSError:
            pass
