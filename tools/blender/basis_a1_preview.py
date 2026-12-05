"""Vorschau-Renders des Basis-Kits Stufe 1 (Doku, keine Spieldaten).

Aufruf (aus dem Repo-Wurzelverzeichnis):
    blender -b --factory-startup --python tools/blender/basis_a1_preview.py
Setzt aus den GLBs in assets/models/base/ einen kleinen Raum (2 x 2 Zellen a 4 m) mit Roehre, Teleporter, Kartentisch,
Tor mit Tuer und Deko zusammen und rendert ihn nach docs/art/ref/base_kit_s1/render.png; dazu ein Modul-Ueberblick
docs/art/ref/base_kit_s1/overview.png. Licht und Boden wie tools/blender/ref_compare.py.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(ROOT, 'docs', 'art', 'ref', 'base_kit_s1')
os.makedirs(OUT, exist_ok=True)


def reset():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def put(name, x, y, rot_deg=0.0, z=0.0, hook=None):
    """Importiert base/<name>.glb und stellt das Modell an (x, y, z) mit Drehung um Z."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, 'assets', 'models', 'base', name + '.glb'))
    new = [o for o in bpy.data.objects if o not in before]
    for o in list(new):
        if o.type == 'MESH' and o.name.startswith('Icosphere'):
            bpy.data.objects.remove(o, do_unlink=True)
    new = [o for o in new if o.name in bpy.data.objects]
    root = bpy.data.objects.new('P_' + name, None)
    bpy.context.scene.collection.objects.link(root)
    root.location = (x, y, z)
    root.rotation_euler = (0, 0, math.radians(rot_deg))
    bpy.context.view_layer.update()
    for o in new:
        if o.parent is None:
            o.parent = root
    bpy.context.view_layer.update()
    return root


def scene_setup(ground=40):
    sc = bpy.context.scene
    for eng in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.render.film_transparent = False
    sc.view_settings.view_transform = 'Standard'
    world = bpy.data.worlds.new('w')
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value = (0.62, 0.68, 0.74, 1)
    bg.inputs['Strength'].default_value = 0.6
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
    sun.data.energy = 2.6
    sun.data.color = (1.0, 0.95, 0.86)
    sun.data.angle = math.radians(3)
    sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=ground, location=(0, 0, -0.21))
    g = bpy.context.active_object
    gm = bpy.data.materials.new('ground')
    gm.use_nodes = True
    gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.36, 0.42, 0.3, 1)
    gm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    g.data.materials.append(gm)


def camera(loc, target, lens=32.0, ortho=None):
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    if ortho:
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = lens
    cam.data.clip_end = 400
    bpy.context.scene.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = cam
    return cam


def render(path, w, h):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def room():
    reset()
    scene_setup()
    # Boden 2 x 2 Zellen
    for cx in (-2, 2):
        for cy in (-2, 2):
            put('base_s1_floor', cx, cy)
    # Nord- und Westwand (fern), Raumseite innen; Suedost-Seiten offen (Schnitt fuer die Kamera)
    put('base_s1_wall', -2, 4, 180)
    put('base_s1_wall_gate', 2, 4, 180)
    d = put('room_door_s1', 2, 4, 180)
    put('base_s1_wall', -4, -2, -90)
    put('base_s1_wall', -4, 2, -90)
    put('base_s1_corner', -4, 4)
    put('base_s1_corner', 4, 4)
    put('base_s1_corner', -4, -4)
    put('base_s1_pillar', -4, 0)
    put('base_s1_pillar', 0, 4)
    # Roehre an der Nordwand, Teleporter, Kartentisch
    put('wood_chute_s1', -2, 3.9, 180)
    put('teleporter_s1', 0.9, -0.9, 200)
    put('map_table_s1', -1.8, -1.6, 90)
    # Deko
    put('base_s1_tarp', 0.2, 3.9, 180, z=1.1)
    put('base_s1_tarp', -3.9, -2.4, -90, z=0.9)
    put('base_s1_barrel', -3.3, 3.2)
    put('base_s1_barrel', -2.7, 3.4)
    put('base_s1_crate', -3.35, -3.3)
    put('base_s1_crate', -2.6, -3.35, 15)
    put('base_s1_crate', -3.3, -3.3, 40, z=0.7)
    put('base_s1_pallet', 3.0, 1.8, 10)
    put('base_s1_bucket', 0.0, 2.6)
    put('base_s1_tube_light', 2.0, 1.2, 0, z=2.5)
    put('base_s1_tube_light', -2.6, -2.9, 90, z=2.5)
    camera((9.5, -10.0, 7.5), (0.2, 0.2, 1.0), lens=30)
    render(os.path.join(OUT, 'render.png'), 1600, 1000)


def overview():
    reset()
    scene_setup(60)
    row1 = ['base_s1_floor', 'base_s1_wall', 'base_s1_wall_gate', 'base_s1_corner', 'base_s1_pillar', 'base_s1_roof']
    deco = ['base_s1_tarp', 'base_s1_bucket', 'base_s1_tube_light', 'base_s1_barrel', 'base_s1_crate',
            'base_s1_pallet']
    x0 = 12.5   # Kamera blickt von +Y nach -Y: +X liegt links, daher von rechts nach links aufbauen
    for k, n in enumerate(row1):
        put(n, x0 - 5.0 * k, 0.0)
        if n == 'base_s1_wall_gate':
            put('room_door_s1', x0 - 5.0 * k, 0.0)
    for k, n in enumerate(deco):
        put(n, x0 - 5.0 * k, -5.5, z=(1.0 if n == 'base_s1_tube_light' else 0.0))
    camera((0.0, 15.0, 21.0), (0.0, -2.8, 0.5), lens=30)
    render(os.path.join(OUT, 'overview.png'), 2000, 1000)


if __name__ == '__main__':
    room()
    overview()
    print('DONE')
