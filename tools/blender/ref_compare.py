"""Vergleichsbild Referenzblatt | Render fuer ein fertiges Modell (Doku, keine Spieldaten).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/ref_compare.py -- <glb> <ref-ordner> [yaw_deg[,yaw2,...]] [elev_deg]
Rendert das GLB mit Eevee in Spiel-aehnlichem Licht (warme Sonne + Himmel, 3/4-Ansicht von vorn links,
Front = Blender +Y) nach docs/art/ref/<ordner>/render.png und setzt docs/art/ref/<ordner>/compare.png
(Referenzblatt links, Render rechts) zusammen. Mehrere Winkel (Komma-Liste) ergeben ein 2-x-2-Raster.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
args = sys.argv[sys.argv.index('--') + 1:]
glb, folder = args[0], args[1]
yaws = [math.radians(float(v)) for v in (args[2] if len(args) > 2 else '-35').split(',')]
elev = math.radians(float(args[3]) if len(args) > 3 else 28.0)
out_dir = os.path.join(ROOT, 'docs', 'art', 'ref', folder)

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, glb))
for o in list(bpy.context.scene.objects):  # Knochen-Anzeigeform des glTF-Imports (geskinnte Figuren)
    if o.type == 'MESH' and o.name.startswith('Icosphere'):
        bpy.data.objects.remove(o, do_unlink=True)
# Ruhepose zeigen (der glTF-Import setzt sonst die erste Animation aktiv)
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
            pb.scale = (1, 1, 1)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
bpy.context.view_layer.update()
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
ctr = (mn + mx) / 2
size = (mx - mn).length

sc = bpy.context.scene
for eng in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        continue
sc.render.resolution_x = 1200
sc.render.resolution_y = 1200
sc.render.film_transparent = False
sc.view_settings.view_transform = 'Standard'
world = bpy.data.worlds.new('w')
sc.world = world
world.use_nodes = True
bg = world.node_tree.nodes['Background']
bg.inputs['Color'].default_value = (0.62, 0.68, 0.74, 1)
bg.inputs['Strength'].default_value = 0.55
sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
sun.data.energy = 2.4
sun.data.color = (1.0, 0.95, 0.86)
sun.data.angle = math.radians(3)
sun.rotation_euler = (math.radians(48), 0, math.radians(-28))
sc.collection.objects.link(sun)
# Boden
bpy.ops.mesh.primitive_plane_add(size=60, location=(ctr.x, ctr.y, 0))
g = bpy.context.active_object
gm = bpy.data.materials.new('ground')
gm.use_nodes = True
gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.36, 0.42, 0.3, 1)
gm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
g.data.materials.append(gm)
# Kamera (orthografisch, 3/4)
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
cam.data.type = 'ORTHO'
cam.data.ortho_scale = size * 1.05
cam.data.clip_end = size * 10
sc.collection.objects.link(cam)
sc.camera = cam
os.makedirs(out_dir, exist_ok=True)
render = os.path.join(out_dir, 'render.png')
shots = []
for i, yaw in enumerate(yaws):
    d = Vector((math.sin(yaw) * math.cos(elev), math.cos(yaw) * math.cos(elev), math.sin(elev)))
    cam.location = ctr + d * size * 3
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = render if len(yaws) == 1 else os.path.join(out_dir, '_view%d.png' % i)
    bpy.ops.render.render(write_still=True)
    shots.append(sc.render.filepath)

# Vergleich: Referenz links, Render rechts (gleiche Hoehe)
import numpy as np  # noqa: E402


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


if len(shots) > 1:
    # Raster aus den Einzelansichten (2 Spalten), Einzelbilder danach loeschen
    tiles = [load(p) for p in shots]
    while len(tiles) % 2:
        tiles.append(np.ones_like(tiles[0]))
    rows = [np.concatenate(tiles[k:k + 2], axis=1) for k in range(0, len(tiles), 2)]
    grid = np.concatenate(rows[::-1], axis=0)
    img = bpy.data.images.new('grid', grid.shape[1], grid.shape[0], alpha=False)
    img.pixels[:] = grid.ravel()
    img.filepath_raw = render
    img.file_format = 'PNG'
    img.save()
    for p in shots:
        os.remove(p)
ref = load(os.path.join(out_dir, 'sheet.png'))
ren = load(render)
H = 1024
ref = scale_to_h(ref, H)
ren = scale_to_h(ren, H)
gap = np.ones((H, 16, 4), dtype=np.float32)
canvas = np.concatenate([ref, gap, ren], axis=1)
canvas[..., 3] = 1.0
out = bpy.data.images.new('cmp', canvas.shape[1], canvas.shape[0], alpha=False)
out.pixels[:] = canvas.ravel()
out.filepath_raw = os.path.join(out_dir, 'compare.png')
out.file_format = 'PNG'
out.save()
print('COMPARE', out.filepath_raw)
