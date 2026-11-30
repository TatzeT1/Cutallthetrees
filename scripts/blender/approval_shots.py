"""Freigabe-Screenshots der Maschinen: je Animationspose ein Bild, Name eingebrannt, als Kontaktbogen.

    blender -b --factory-startup -P scripts/blender/approval_shots.py -- build/screenshots/approval
"""

import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(globals().get('__file__', '.')))
sys.path.insert(0, HERE)
import kahl_preview as P  # noqa: E402

OUT = os.path.abspath(sys.argv[sys.argv.index('--') + 1])
os.makedirs(OUT, exist_ok=True)


def load_module(fn):
    p = os.path.join(HERE, fn)
    g = {'__name__': 'mod', '__file__': p}
    exec(open(p, encoding='utf-8').read(), g)
    return g


def stamp(text):
    r = bpy.context.scene.render
    r.use_stamp = True
    for a in dir(r):
        if a.startswith('use_stamp_') and a not in ('use_stamp_note',):
            try:
                setattr(r, a, False)
            except Exception:
                pass
    r.use_stamp_note = True
    r.stamp_note_text = text
    r.stamp_font_size = 26
    r.stamp_foreground = (0.1, 0.1, 0.1, 1)
    r.stamp_background = (0.93, 0.95, 0.91, 0.9)


def frame(objs, cam, path, label, res=(900, 900), elev=18, yaw=140, pad=1.15):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (mn + mx) / 2
    size = max((mx - mn).length, 0.5) * pad
    stamp(label)
    cam.data.sensor_fit = 'AUTO'
    P.render_panel(cam, ctr, size, res, path, elev_deg=elev, yaw_deg=yaw)
    cam.data.ortho_scale = size


def sheet(paths, cols, out_path, max_width=2400):
    import numpy as np
    ims = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        w, h = im.size
        ims.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    h, w = ims[0].shape[:2]
    rows = math.ceil(len(ims) / cols)
    canvas = np.ones((rows * h, cols * w, 4), dtype=np.float32)
    canvas[..., :3] = P.BG
    for i, a in enumerate(ims):
        r, c = divmod(i, cols)
        y0 = (rows - 1 - r) * h
        canvas[y0:y0 + h, c * w:(c + 1) * w] = a
    out = bpy.data.images.new('sheet', canvas.shape[1], canvas.shape[0], alpha=False)
    out.pixels[:] = canvas.ravel()
    if canvas.shape[1] > max_width:
        out.scale(max_width, int(canvas.shape[0] * max_width / canvas.shape[1]))
    out.filepath_raw = out_path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)


def only(visible):
    for o in bpy.context.scene.objects:
        if o.type in ('MESH', 'FONT', 'ARMATURE'):
            o.hide_render = o not in visible


# ------------------------------------------------------------------ Maschinen
M = load_module('machines.py')
shots = []
arm, parts, acts = M['build_harvester']()
cam = P.setup_scene(900, 700)
bpy.ops.mesh.primitive_cylinder_add(radius=0.25, depth=4.5, location=(2.4, 5.5, 2.25))
marker = bpy.context.active_object
for an, fr, yaw, label in (('Idle', 0, 140, 'Idle / Ruhepose'), ('Drive', 6, 220, 'Drive (Raeder drehen, Loop)'),
                           ('Reach', 48, 140, 'Reach (Ende: Kopf am Baum, 6 m / 1 m)'), ('Grab', 16, 120, 'Grab (Greifer zu)'),
                           ('Cut', 12, 120, 'Cut (Schwert schwenkt durch)'), ('Lift', 40, 120, 'Lift (anheben + kippen)')):
    M['set_pose_from_action'](arm, bpy.data.actions[an], fr)
    vis = parts + ([marker] if an in ('Reach', 'Grab', 'Cut', 'Lift') else [])
    only(vis)
    p = os.path.join(OUT, f'_h_{an}.png')
    frame(vis, cam, p, f'harvester: {label}', res=(900, 700), elev=22, yaw=yaw, pad=1.1)
    shots.append(p)
# Kopf-Detail
M['set_pose_from_action'](arm, bpy.data.actions['Cut'], 12)
head_parts = [o for o in parts if any(k in o.name for k in ('head', 'claw', 'saw'))]
only(head_parts + [marker])
p = os.path.join(OUT, '_h_head.png')
frame(head_parts, cam, p, 'harvester: Faellkopf am Stamm (Cut, Frame 12, von oben)', res=(900, 700), elev=75, yaw=200,
      pad=1.4)
shots.append(p)
M['set_pose_from_action'](arm, bpy.data.actions['Grab'], 0)
only(head_parts)
p = os.path.join(OUT, '_h_head_open.png')
frame(head_parts, cam, p, 'harvester: Faellkopf offen, ohne Stamm (Grab, Frame 0)', res=(900, 700), elev=30, yaw=200,
      pad=1.4)
shots.append(p)
sheet(shots, 2, os.path.join(OUT, '04_harvester_poses.png'), max_width=1800)

shots = []
arm, parts, acts = M['build_drone']()
cam = P.setup_scene(900, 700)
for an, fr, yaw, el, label in (('Hover', 0, 150, 20, 'Hover (Lichter an)'), ('Hover', 8, 210, 20, 'Hover (Lichter aus)'),
                               ('Fly', 8, 90, 10, 'Fly (Neigung nach vorn)'), ('Fire', 6, 150, 12, 'Fire (Laser gluehen)'),
                               ('Hover', 0, 0, 89, 'Draufsicht'), ('Hover', 0, 330, 25, 'Rueckansicht (Hecklicht)')):
    M['set_pose_from_action'](arm, bpy.data.actions[an], fr)
    only(parts)
    p = os.path.join(OUT, f'_d_{len(shots):02d}.png')
    frame(parts, cam, p, f'drone: {label}', res=(900, 700), elev=el, yaw=yaw, pad=1.0)
    shots.append(p)
sheet(shots, 3, os.path.join(OUT, '05_drone_poses.png'), max_width=2400)

for f in os.listdir(OUT):
    if f.startswith('_'):
        os.remove(os.path.join(OUT, f))
print('DONE')
