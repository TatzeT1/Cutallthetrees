class_name RoomPropsWork
extends RefCounted
## Requisiten von Werkstatt (Sperrholz, Balkendecke, Lochwand mit Werkzeug, warme Hängelampen,
## Späne) und Gym (Gummimatten, Konzernplakate ohne Text, Boxsack an Kette, kaltes Licht); Teil
## von [RoomProps].

const SEED: int = 20261206


static func workshop(
	b: RoomBatch, root: Node3D, rect: Rect2, h: float, lights: Array[OmniLight3D]
) -> void:
	var inset: float = RoomLook.INSET
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	var cz: float = rect.get_center().y
	var wood: StandardMaterial3D = RoomMats.tiled("beam", 2)
	var steel: StandardMaterial3D = RoomMats.flat(Color(0.5, 0.52, 0.54), 0.4, 0.7)
	var olive: StandardMaterial3D = RoomMats.flat(RoomProps.OLIVE, 0.7, 0.2)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	# Balkendecke: Längsbalken alle 4,4 m, ein Querbalken in der Mitte.
	var n: int = int((rect.size.x - 1.0) / 4.4)
	for k: int in n:
		b.box(
			wood,
			Vector3(x0 + 2.2 + 4.4 * float(k), h - 0.17, cz),
			Vector3(0.26, 0.32, rect.size.y - 0.5)
		)
	b.box(wood, Vector3(rect.get_center().x, h - 0.5, cz), Vector3(rect.size.x - 0.5, 0.3, 0.26))
	# Lochwand mit Werkzeug an der Westwand.
	var pz: float = z0 + 15.0
	b.box(
		RoomMats.flat(Color(0.2, 0.12, 0.06)),
		Vector3(x0 + inset + 0.02, 1.9, pz),
		Vector3(0.04, 1.62, 6.3)
	)
	b.panel(
		RoomMats.tiled("pegboard", 2), Vector3(x0 + inset + 0.05, 1.9, pz), Vector2(1, 0), 6.2, 1.5
	)
	for k2: int in 15:
		var tz: float = pz - 2.8 + 0.4 * float(k2)
		var ty: float = 1.9 + rng.randf_range(-0.2, 0.2)
		var tx: float = x0 + inset + 0.09
		match k2 % 4:
			0:
				b.box(steel, Vector3(tx, ty, tz), Vector3(0.04, 0.55, 0.05))
				b.box(steel, Vector3(tx, ty + 0.3, tz), Vector3(0.04, 0.14, 0.12))
			1:
				b.box(
					RoomMats.flat(Color(0.7, 0.35, 0.1)),
					Vector3(tx, ty - 0.1, tz),
					Vector3(0.05, 0.4, 0.05)
				)
				b.box(steel, Vector3(tx, ty + 0.15, tz), Vector3(0.06, 0.1, 0.2))
			2:
				b.box(steel, Vector3(tx, ty, tz), Vector3(0.025, 0.2, 0.5))
				b.box(
					RoomMats.flat(Color(0.7, 0.35, 0.1)),
					Vector3(tx, ty - 0.02, tz - 0.3),
					Vector3(0.05, 0.1, 0.12)
				)
			_:
				b.box(
					RoomMats.flat(Color(0.7, 0.35, 0.1)),
					Vector3(tx, ty, tz),
					Vector3(0.05, 0.38, 0.06)
				)
				b.box(steel, Vector3(tx, ty + 0.22, tz), Vector3(0.04, 0.1, 0.1))
	# Regale an der Nordwand mit Kisten und Dosen.
	for lvl: int in 3:
		var sy: float = 0.7 + 0.75 * float(lvl)
		b.box(wood, Vector3(x0 + 24.0, sy, z1 - inset - 0.2), Vector3(6.0, 0.06, 0.4))
		for k3: int in 5:
			var w: float = rng.randf_range(0.35, 0.6)
			var c: StandardMaterial3D = (
				olive if k3 % 2 == 0 else RoomMats.flat(Color(0.45, 0.5, 0.52), 0.6, 0.4)
			)
			b.box(
				c,
				Vector3(x0 + 21.6 + 1.1 * float(k3), sy + 0.2, z1 - inset - 0.2),
				Vector3(w, 0.34, 0.34)
			)
	for px: float in [21.0, 27.0]:
		b.box(wood, Vector3(x0 + px, 1.1, z1 - inset - 0.2), Vector3(0.08, 2.2, 0.4))
	# Spinde und Erste-Hilfe-Kasten an der Ostwand.
	for k4: int in 3:
		b.box(
			olive,
			Vector3(x1 - inset - 0.3, 0.95, z0 + 7.0 + 0.62 * float(k4)),
			Vector3(0.6, 1.9, 0.6)
		)
	b.box(
		RoomMats.flat(Color(0.85, 0.85, 0.8)),
		Vector3(x1 - inset - 0.08, 1.6, z0 + 11.5),
		Vector3(0.16, 0.4, 0.4)
	)
	b.box(
		RoomMats.flat(Color(0.7, 0.1, 0.08)),
		Vector3(x1 - inset - 0.17, 1.6, z0 + 11.5),
		Vector3(0.02, 0.24, 0.08)
	)
	# Plan an der Nordwand.
	b.panel(
		RoomMats.picture("poster_a"),
		Vector3(x0 + 4.6, 1.9, z1 - inset - 0.03),
		Vector2(0, -1),
		1.2,
		1.7
	)
	# Matte vor der Tür zur Maschinenhalle.
	b.slab(
		RoomMats.flat(Color(0.06, 0.06, 0.06), 1.0),
		Rect2(x0 + 16.2, z0 + 0.2, 3.6, 1.1),
		0.012,
		true
	)
	# Späne am Boden.
	var chip: StandardMaterial3D = RoomMats.flat(Color(0.78, 0.6, 0.35), 0.95)
	for k5: int in 90:
		b.box(
			chip,
			Vector3(
				rng.randf_range(x0 + 6.0, x1 - 4.0), 0.012, rng.randf_range(z0 + 3.0, z1 - 3.0)
			),
			Vector3(rng.randf_range(0.08, 0.2), 0.02, rng.randf_range(0.04, 0.09)),
			rng.randf() * TAU
		)
	# Warme Hängelampen im Raster.
	for lx: float in [11.0, 33.0]:
		for lz: float in [9.0, 24.0]:
			RoomProps.hanging_lamp(
				root,
				Vector3(x0 + lx, h - 0.05, z0 + lz),
				h - 3.2,
				Color(0.1, 0.1, 0.1),
				Color(1.0, 0.82, 0.5),
				0.6
			)
			lights.append(
				RoomProps.light(
					root, Vector3(x0 + lx, h - 1.5, z0 + lz), Color(1.0, 0.74, 0.42), 4.2, 18.0
				)
			)


static func gym(
	b: RoomBatch, root: Node3D, rect: Rect2, h: float, lights: Array[OmniLight3D]
) -> void:
	var inset: float = RoomLook.INSET
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	var cx: float = rect.get_center().x
	var steel: StandardMaterial3D = RoomMats.flat(Color(0.2, 0.22, 0.25), 0.5, 0.6)
	var olive: StandardMaterial3D = RoomMats.flat(RoomProps.OLIVE, 0.7, 0.2)
	# Leuchtbänder in kaltem Licht.
	var panel: StandardMaterial3D = RoomMats.glow(Color(0.82, 0.92, 1.0), 1.7)
	for zz: float in [z0 + 8.0, z0 + 14.0]:
		b.box(steel, Vector3(cx, h - 0.04, zz), Vector3(3.4, 0.05, 0.62))
		b.box(panel, Vector3(cx, h - 0.075, zz), Vector3(3.2, 0.03, 0.44))
		lights.append(
			RoomProps.light(root, Vector3(cx, h - 0.9, zz), Color(0.8, 0.9, 1.0), 4.0, 16.0)
		)
	# Konzernplakate ohne Text.
	b.panel(
		RoomMats.picture("poster_a"),
		Vector3(x0 + inset + 0.03, 1.9, z0 + 13.0),
		Vector2(1, 0),
		1.3,
		1.8
	)
	b.panel(
		RoomMats.picture("poster_b"),
		Vector3(x1 - inset - 0.03, 1.9, z0 + 13.0),
		Vector2(-1, 0),
		1.3,
		1.8
	)
	b.panel(
		RoomMats.picture("poster_b"),
		Vector3(x0 + 3.0, 1.9, z1 - inset - 0.03),
		Vector2(0, -1),
		1.2,
		1.7
	)
	# Spinde an der Ostwand.
	for k: int in 3:
		b.box(
			olive,
			Vector3(x1 - inset - 0.3, 0.95, z0 + 3.0 + 0.62 * float(k)),
			Vector3(0.6, 1.9, 0.6)
		)
	# Boxsack an der Kette.
	var bag_at: Vector3 = Vector3(x1 - 3.0, 0.0, z0 + 5.5)
	b.box(steel, Vector3(bag_at.x, h - 0.04, bag_at.z), Vector3(0.5, 0.08, 0.5))
	var chain: BoxMesh = BoxMesh.new()
	chain.size = Vector3(0.04, 1.0, 0.04)
	chain.material = RoomMats.flat(Color(0.35, 0.37, 0.4), 0.4, 0.8)
	var cn: MeshInstance3D = MeshInstance3D.new()
	cn.mesh = chain
	cn.position = Vector3(bag_at.x, h - 0.58, bag_at.z)
	cn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(cn)
	var bag: CylinderMesh = CylinderMesh.new()
	bag.top_radius = 0.24
	bag.bottom_radius = 0.24
	bag.height = 1.15
	bag.radial_segments = 12
	bag.rings = 1
	bag.material = RoomMats.flat(Color(0.62, 0.1, 0.08), 0.55)
	var bn: MeshInstance3D = MeshInstance3D.new()
	bn.name = "PunchingBag"
	bn.mesh = bag
	bn.position = Vector3(bag_at.x, h - 1.0 - 0.57, bag_at.z)
	bn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bn)
