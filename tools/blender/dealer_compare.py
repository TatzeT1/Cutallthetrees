"""Vergleichsbilder fuer den Kasino-Dealer (Doku, keine Spieldaten).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/dealer_compare.py
Rendert assets/models/characters/dealer/dealer.glb (Ruhepose, Karte und Kugel ausgeblendet) mit Eevee:
- docs/art/ref/dealer/compare.png: Referenz-Turnaround | Render Front / Seite / Ruecken (orthografisch)
- docs/art/ref/dealer/render.png:  3/4-Ansicht beleuchtet
Muster: tools/blender/ref_compare.py.
"""

import math
import os

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
GLB = os.path.join(ROOT, 'assets', 'models', 'characters', 'dealer', 'dealer.glb')
OUT = os.path.join(ROOT, 'docs', 'art', 'ref', 'dealer')

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.import_scene.gltf(filepath=GLB)
for o in list(bpy.context.scene.objects):
    if o.type == 'MESH' and o.name.startswith('Icosphere'):
        bpy.data.objects.remove(o, do_unlink=True)
for o in bpy.context.scene.objects:
    if o.type == 'ARMATURE':
        if o.animation_data:
            o.animation_data.action = None
            for tr in o.animation_data.nla_tracks:
                tr.mute = True
        for pb in o.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.rotation_euler = (0, 0, 0)
            pb.scale = (0.001, 0.001, 0.001) if pb.name in ('card', 'ball') else (1, 1, 1)
bpy.context.view_layer.update()
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
ctr = (mn + mx) / 2

sc = bpy.context.scene
for eng in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        continue
sc.view_settings.view_transform = 'Standard'
world = bpy.data.worlds.new('w')
sc.world = world
world.use_nodes = True
bg = world.node_tree.nodes['Background']
bg.inputs['Color'].default_value = (0.92, 0.92, 0.92, 1)
bg.inputs['Strength'].default_value = 0.75
sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
sun.data.energy = 2.6
sun.data.color = (1.0, 0.96, 0.9)
sun.data.angle = math.radians(5)
sc.collection.objects.link(sun)
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
cam.data.type = 'ORTHO'
cam.data.clip_end = 50
sc.collection.objects.link(cam)
sc.camera = cam
os.makedirs(OUT, exist_ok=True)


def shot(path, yaw_deg, elev_deg, w, h, ortho):
    yaw, elev = math.radians(yaw_deg), math.radians(elev_deg)
    d = Vector((math.sin(yaw) * math.cos(elev), math.cos(yaw) * math.cos(elev), math.sin(elev)))
    cam.location = ctr + d * 6
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    cam.data.ortho_scale = ortho
    # Licht von vorn oben links der Kamera
    sun.rotation_euler = (math.radians(50), 0, yaw + math.radians(-35) + math.pi)
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def load(p):
    im = bpy.data.images.load(p, check_existing=False)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return a


def scale_to_h(a, h):
    sh, sw = a.shape[:2]
    w = int(round(sw * h / sh))
    ys = (np.arange(h) * sh / h).astype(int)
    xs = (np.arange(w) * sw / w).astype(int)
    return a[ys][:, xs]


def save(arr, path):
    arr = arr.copy()
    arr[..., 3] = 1.0
    img = bpy.data.images.new('o', arr.shape[1], arr.shape[0], alpha=False)
    img.pixels[:] = arr.ravel()
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()


H = 1024
views = []
for k, yaw in enumerate((0, 90, 180)):
    views.append(load(shot(os.path.join(OUT, '_v%d.png' % k), yaw, 3, 600, 1000, 1.95)))
shot(os.path.join(OUT, 'render.png'), -35, 16, 1000, 1200, 2.0)
ref = scale_to_h(load(os.path.join(OUT, 'turnaround.png')), H)
gap = np.ones((H, 24, 4), dtype=np.float32)
row = [ref, gap] + [scale_to_h(v, H) for v in views]
save(np.concatenate(row, axis=1), os.path.join(OUT, 'compare.png'))
for k in range(3):
    os.remove(os.path.join(OUT, '_v%d.png' % k))
print('COMPARE done')
