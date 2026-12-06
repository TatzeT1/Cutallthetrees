class_name RoomDoorLook
extends RefCounted
## Türen zwischen den Starträumen ([RoomLook]): statt des orangen Stufen-Kits eine schlichte Zarge
## im Rahmenton des Raums (dunkle Metallzarge, in der Werkstatt Holz), ein Durchgang mit Boden,
## Decke und Seitenwänden im Raum-Material und ein Türblatt im selben Ton. Der Durchgang liegt in
## der Wandspalte zwischen den Räumen (ein Feld breit); die Kollision bleibt bei [BaseRoomsView].

## Lichte Breite des Durchgangs (m), Dicke der Seitenwand und Tiefe der Zarge.
const OPEN_W: float = 3.4
const WALL_T: float = 0.3
const JAMB_D: float = 0.12
const HEADER_H: float = 0.18


## Optik der Tür [param o]: der erste Raum mit eigener Optik, sonst "" (Kit).
static func look_of(def: DefsBase.BaseDef, o: DefsBase.DoorDef) -> String:
	for id: String in [o.room_a, o.room_b]:
		var r: DefsBase.RoomDef = def.room(id)
		if r != null and r.look != "":
			return r.look
	return ""


## Weltrechteck der Türfelder von [param o] (Vereinigung).
static func rect_of(o: DefsBase.DoorDef) -> Rect2:
	var u: Rect2 = Rect2()
	for i: int in o.cells.size():
		var c: Vector2i = o.cells[i]
		var cr: Rect2 = FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1))
		u = cr if i == 0 else u.merge(cr)
	return u


## Durchgang über dem Türfeld [param u]: Boden, Decke in Türhöhe, Seitenwände und Zarge an beiden
## Wandflächen.
static func tunnel(parent: Node3D, look: String, u: Rect2, stage: int) -> void:
	var cfg: Dictionary = RoomLook.CFG[look]
	var frame: Material = RoomMats.flat(cfg["frame"] as Color, 0.6, 0.2)
	var floor_mat: Material = RoomMats.tiled(cfg["floor"] as String, stage)
	var b: RoomBatch = RoomBatch.new()
	var pad: float = RoomLook.INSET
	var dh: float = BaseRoomsView.DOOR_H
	var along_z: bool = u.size.x > u.size.y
	var c: Vector2 = u.get_center()
	var depth: float = (u.size.y if along_z else u.size.x) + 2.0 * pad
	var ext: Rect2 = (
		u.grow_individual(0.0, pad, 0.0, pad) if along_z else u.grow_individual(pad, 0.0, pad, 0.0)
	)
	b.slab(floor_mat, u, 0.004, true)
	b.slab(frame, ext, dh, false)
	for sgn: float in [-1.0, 1.0]:
		var off: float = sgn * (OPEN_W * 0.5 + WALL_T * 0.5)
		if along_z:
			b.box(frame, Vector3(c.x + off, dh * 0.5, c.y), Vector3(WALL_T, dh, depth))
		else:
			b.box(frame, Vector3(c.x, dh * 0.5, c.y + off), Vector3(depth, dh, WALL_T))
	# Zarge: Pfosten und Sturz an beiden Wandflächen, ragen wenig in den Raum.
	for sgn2: float in [-1.0, 1.0]:
		var edge: float = sgn2 * (depth * 0.5 - JAMB_D * 0.5 + 0.03)
		for sgn3: float in [-1.0, 1.0]:
			var lat: float = sgn3 * (OPEN_W * 0.5 + WALL_T * 0.5)
			if along_z:
				b.box(
					frame,
					Vector3(c.x + lat, dh * 0.5, c.y + edge),
					Vector3(WALL_T + 0.12, dh, JAMB_D)
				)
			else:
				b.box(
					frame,
					Vector3(c.x + edge, dh * 0.5, c.y + lat),
					Vector3(JAMB_D, dh, WALL_T + 0.12)
				)
		if along_z:
			b.box(
				frame,
				Vector3(c.x, dh - HEADER_H * 0.5, c.y + edge),
				Vector3(OPEN_W + 0.6, HEADER_H, JAMB_D)
			)
		else:
			b.box(
				frame,
				Vector3(c.x + edge, dh - HEADER_H * 0.5, c.y),
				Vector3(JAMB_D, HEADER_H, OPEN_W + 0.6)
			)
	b.flush(parent, "DoorFrame")


## Türblatt (hebt sich nach oben): Platte im Rahmenton mit Griffleiste; Ursprung am Boden.
static func leaf(look: String, width: float, yaw: float, door_id: String) -> Node3D:
	var cfg: Dictionary = RoomLook.CFG[look]
	var n: Node3D = Node3D.new()
	n.name = "Door_" + door_id
	n.basis = Basis(Vector3.UP, yaw)
	var b: RoomBatch = RoomBatch.new()
	var dh: float = BaseRoomsView.DOOR_H
	var mat: Material = RoomMats.flat(cfg["frame"] as Color, 0.55, 0.25)
	var bar: Material = RoomMats.flat(Color(0.7, 0.62, 0.2), 0.5, 0.3)
	b.box(mat, Vector3(0.0, dh * 0.5, 0.0), Vector3(width, dh, 0.12))
	b.box(bar, Vector3(0.0, dh * 0.5, 0.0), Vector3(width * 0.9, 0.1, 0.14))
	b.box(bar, Vector3(0.0, 0.35, 0.0), Vector3(width * 0.9, 0.2, 0.14))
	b.flush(n, "Leaf")
	return n
