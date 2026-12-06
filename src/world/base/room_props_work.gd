class_name RoomPropsWork
extends RefCounted
## Requisiten von Werkstatt (Sperrholz, Balkendecke, Lochwand hinter den ersten Hand-Stationen,
## warme Hängelampen, Späne, Kanister, Regale) und Gym (Gummimatten, Konzernplakate ohne Text,
## Boxsack an Kette, Spinde, Hantelablage, kaltes Licht); Teil von [RoomProps].

const SEED: int = 20261206


static func workshop(
	b: RoomBatch,
	root: Node3D,
	rect: Rect2,
	h: float,
	lights: Array[OmniLight3D],
	doors: Array[Rect2]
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
	var orange: StandardMaterial3D = RoomMats.flat(Color(0.7, 0.35, 0.1))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	# Balkendecke: Querbalken alle 6 m, ein Längsbalken in der Mitte.
	for sx: float in [3.0, 9.0, 15.0, 21.0]:
		b.box(wood, Vector3(x0 + sx, h - 0.17, cz), Vector3(0.26, 0.32, rect.size.y - 0.5))
	b.box(wood, Vector3(rect.get_center().x, h - 0.5, cz), Vector3(rect.size.x - 0.5, 0.26, 0.26))
	# Werkbank an der Nordwand mit Lochwand direkt dahinter, neben der ersten Hand-Station.
	var px: float = x0 + 3.0
	var pz: float = z1 - inset
	var bench: StandardMaterial3D = RoomMats.flat(Color(0.55, 0.38, 0.2), 0.9)
	var dark: StandardMaterial3D = RoomMats.flat(Color(0.14, 0.1, 0.07), 0.8)
	b.box(bench, Vector3(px, 0.92, pz - 0.42), Vector3(5.2, 0.07, 0.76))
	b.box(dark, Vector3(px, 0.3, pz - 0.42), Vector3(5.0, 0.05, 0.62))
	for lx: float in [-2.5, 2.5]:
		for lz: float in [-0.12, -0.72]:
			b.box(dark, Vector3(px + lx, 0.45, pz + lz), Vector3(0.08, 0.9, 0.08))
	b.box(steel, Vector3(px - 0.9, 1.04, pz - 0.5), Vector3(0.2, 0.18, 0.3))
	b.box(
		RoomMats.flat(Color(0.7, 0.1, 0.08), 0.5),
		Vector3(px + 1.9, 1.2, pz - 0.45),
		Vector3(0.7, 0.45, 0.45)
	)
	b.box(wood, Vector3(px + 0.3, 1.0, pz - 0.5), Vector3(0.9, 0.06, 0.3), 0.15)
	b.box(orange, Vector3(px - 1.8, 1.0, pz - 0.35), Vector3(0.3, 0.1, 0.1), 0.6)
	b.box(
		RoomMats.flat(Color(0.12, 0.07, 0.04)),
		Vector3(px, 2.05, pz - 0.02),
		Vector3(5.5, 1.5, 0.04)
	)
	b.panel(RoomMats.tiled("pegboard", 2), Vector3(px, 2.05, pz - 0.05), Vector2(0, -1), 5.4, 1.4)
	for k2: int in 14:
		var tx: float = px - 2.4 + 0.37 * float(k2)
		var ty: float = 2.1 + rng.randf_range(-0.2, 0.2)
		var tz: float = pz - 0.09
		match k2 % 4:
			0:
				b.box(steel, Vector3(tx, ty, tz), Vector3(0.05, 0.55, 0.04))
				b.box(steel, Vector3(tx, ty + 0.3, tz), Vector3(0.12, 0.14, 0.04))
			1:
				b.box(orange, Vector3(tx, ty - 0.1, tz), Vector3(0.05, 0.4, 0.05))
				b.box(steel, Vector3(tx, ty + 0.15, tz), Vector3(0.2, 0.1, 0.06))
			2:
				b.box(steel, Vector3(tx, ty, tz), Vector3(0.5, 0.025, 0.02))
				b.box(orange, Vector3(tx - 0.3, ty - 0.02, tz), Vector3(0.12, 0.05, 0.05))
			_:
				b.box(orange, Vector3(tx, ty, tz), Vector3(0.06, 0.38, 0.05))
				b.box(steel, Vector3(tx, ty + 0.22, tz), Vector3(0.1, 0.1, 0.04))
	# Arbeitsleuchte über der Lochwand.
	b.box(
		RoomMats.flat(Color(0.1, 0.1, 0.1)), Vector3(px, 2.95, pz - 0.14), Vector3(2.0, 0.08, 0.2)
	)
	b.box(
		RoomMats.glow(Color(1.0, 0.9, 0.7), 1.6),
		Vector3(px, 2.9, pz - 0.14),
		Vector3(1.8, 0.03, 0.14)
	)
	lights.append(
		RoomProps.light(root, Vector3(px, 2.6, pz - 1.0), Color(1.0, 0.86, 0.66), 2.6, 8.0)
	)
	# Zweite Werkbank mit Kappsäge an der Südwand (Platz neben den Stationen) und Plan an der Nordwand.
	var sb: float = z0 + inset
	b.box(bench, Vector3(x0 + 20.0, 0.92, sb + 0.45), Vector3(3.6, 0.07, 0.8))
	b.box(dark, Vector3(x0 + 20.0, 0.3, sb + 0.45), Vector3(3.4, 0.05, 0.66))
	for lx2: float in [-1.75, 1.75]:
		for lz2: float in [0.1, 0.8]:
			b.box(dark, Vector3(x0 + 20.0 + lx2, 0.45, sb + lz2), Vector3(0.08, 0.9, 0.08))
	b.box(
		RoomMats.flat(Color(0.25, 0.3, 0.32), 0.5, 0.4),
		Vector3(x0 + 19.4, 1.1, sb + 0.45),
		Vector3(0.7, 0.3, 0.45)
	)
	b.box(steel, Vector3(x0 + 19.4, 1.37, sb + 0.45), Vector3(0.5, 0.04, 0.5), 0.3)
	b.box(
		RoomMats.flat(Color(0.12, 0.12, 0.12), 0.7),
		Vector3(x0 + 21.2, 1.1, sb + 0.45),
		Vector3(0.5, 0.3, 0.4)
	)
	b.box(wood, Vector3(x0 + 20.4, 1.0, sb + 0.5), Vector3(1.0, 0.06, 0.2), -0.1)
	b.panel(
		RoomMats.picture("poster_a"),
		Vector3(x0 + 22.9, 1.9, z1 - inset - 0.03),
		Vector2(0, -1),
		1.2,
		1.7
	)
	# Späne-Absaugung: Rohr unter der Decke über der Mittelgasse mit Abgängen.
	var duct: StandardMaterial3D = RoomMats.flat(Color(0.45, 0.46, 0.47), 0.5, 0.6)
	b.box(duct, Vector3(x0 + 14.0, h - 0.95, z0 + 8.0), Vector3(16.0, 0.42, 0.42))
	for dx: float in [8.0, 12.0, 16.0, 20.0]:
		b.box(duct, Vector3(x0 + dx, h - 1.6, z0 + 8.0), Vector3(0.2, 1.3, 0.2))
		b.box(
			RoomMats.flat(Color(0.1, 0.1, 0.1)),
			Vector3(x0 + dx, h - 0.95, z0 + 8.0),
			Vector3(0.5, 0.1, 0.5)
		)
	# Regale an der Ostwand mit Kisten und Dosen.
	var ex: float = x1 - inset
	for lvl: int in 3:
		var sy: float = 0.7 + 0.75 * float(lvl)
		b.box(wood, Vector3(ex - 0.2, sy, z0 + 5.5), Vector3(0.4, 0.06, 8.0))
		for k3: int in 6:
			var w: float = rng.randf_range(0.3, 0.55)
			var c: StandardMaterial3D = (
				olive if k3 % 2 == 0 else RoomMats.flat(Color(0.45, 0.5, 0.52), 0.6, 0.4)
			)
			b.box(
				c, Vector3(ex - 0.2, sy + 0.2, z0 + 2.0 + 1.3 * float(k3)), Vector3(0.32, 0.34, w)
			)
	for pz2: float in [1.4, 5.5, 9.6]:
		b.box(wood, Vector3(ex - 0.2, 1.1, z0 + pz2), Vector3(0.4, 2.2, 0.08))
	# Spinde und Erste-Hilfe-Kasten an der Ostwand (Nordteil).
	RoomKit.lockers(b, Vector3(ex - 0.27, 0.0, z0 + 12.9), -PI * 0.5, 4, RoomProps.OLIVE)
	b.box(
		RoomMats.flat(Color(0.85, 0.85, 0.8)),
		Vector3(ex - 0.08, 1.6, z0 + 10.9),
		Vector3(0.16, 0.4, 0.4)
	)
	b.box(
		RoomMats.flat(Color(0.7, 0.1, 0.08)),
		Vector3(ex - 0.17, 1.6, z0 + 10.9),
		Vector3(0.02, 0.24, 0.08)
	)
	# Kanister, Kisten und Späne an der Westwand und in den Ecken.
	var wx: float = x0 + inset
	for k4: int in 4:
		var cols: Array[Color] = [
			Color(0.7, 0.55, 0.1),
			Color(0.7, 0.1, 0.08),
			Color(0.15, 0.3, 0.55),
			Color(0.7, 0.55, 0.1)
		]
		RoomKit.jerrycan(
			b, Vector3(wx + 0.3, 0.0, z0 + 10.6 + 0.4 * float(k4 % 2)), 0.3 * float(k4), cols[k4]
		)
		if k4 > 1:
			RoomKit.jerrycan(
				b, Vector3(wx + 0.3, 0.46, z0 + 10.6 + 0.4 * float(k4 % 2)), 0.1, cols[k4 - 2]
			)
	RoomKit.crate(b, Vector3(wx + 0.5, 0.0, z0 + 15.2), Vector3(0.8, 0.6, 0.7), 0.1)
	RoomKit.crate(
		b,
		Vector3(wx + 0.45, 0.6, z0 + 15.2),
		Vector3(0.6, 0.4, 0.5),
		-0.2,
		RoomKit.CRATE.darkened(0.2)
	)
	RoomKit.chips(b, Vector3(x0 + 5.0, 0.0, z0 + 5.0), 1.1)
	RoomKit.chips(b, Vector3(x0 + 15.5, 0.0, z0 + 11.0), 1.3)
	RoomKit.chips(b, Vector3(x0 + 21.5, 0.0, z0 + 14.5), 1.0)
	RoomKit.chips(b, Vector3(x0 + 11.0, 0.0, z0 + 5.4), 0.8)
	RoomKit.pallet(b, Vector3(x0 + 21.0, 0.0, z0 + 14.9), 0.5)
	RoomKit.log_stack(b, Vector3(x0 + 1.0, 0.0, z0 + 7.3), PI * 0.5, 1.6, 2)
	# Späne am Boden.
	var chip: StandardMaterial3D = RoomMats.flat(Color(0.78, 0.6, 0.35), 0.95)
	for k5: int in 70:
		b.box(
			chip,
			Vector3(
				rng.randf_range(x0 + 4.0, x1 - 2.0), 0.012, rng.randf_range(z0 + 1.0, z1 - 1.0)
			),
			Vector3(rng.randf_range(0.08, 0.2), 0.02, rng.randf_range(0.04, 0.09)),
			rng.randf() * TAU
		)
	# Matte vor der Tür zur Maschinenhalle und zur Annahme.
	for g: Rect2 in doors:
		RoomProps.door_mat(b, g, rect, Color(0.06, 0.06, 0.06))
	# Warme Hängelampen über den Gassen, Fülllicht in den Ecken.
	for lx: float in [9.0, 17.0]:
		for lz: float in [5.0, 11.0]:
			RoomProps.hanging_lamp(
				root,
				Vector3(x0 + lx, h - 0.05, z0 + lz),
				h - 3.1,
				Color(0.1, 0.1, 0.1),
				Color(1.0, 0.82, 0.5),
				0.6
			)
			lights.append(
				RoomProps.light(
					root, Vector3(x0 + lx, h - 1.3, z0 + lz), Color(1.0, 0.84, 0.62), 4.4, 14.0
				)
			)
	for fill: Vector2 in [
		Vector2(2.0, 14.0),
		Vector2(22.0, 14.0),
		Vector2(2.5, 2.5),
		Vector2(22.0, 2.5),
		Vector2(12.0, 8.0)
	]:
		lights.append(
			RoomProps.light(
				root, Vector3(x0 + fill.x, h - 1.0, z0 + fill.y), Color(1.0, 0.86, 0.68), 2.4, 10.0
			)
		)


static func gym(
	b: RoomBatch,
	root: Node3D,
	rect: Rect2,
	h: float,
	lights: Array[OmniLight3D],
	doors: Array[Rect2]
) -> void:
	var inset: float = RoomLook.INSET
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	var steel: StandardMaterial3D = RoomMats.flat(Color(0.2, 0.22, 0.25), 0.5, 0.6)
	var cz: float = rect.get_center().y
	# Leuchtbänder in kaltem Licht.
	var panel: StandardMaterial3D = RoomMats.glow(Color(0.82, 0.92, 1.0), 1.7)
	for sx: float in [3.0, 7.0, 11.0]:
		b.box(steel, Vector3(x0 + sx, h - 0.04, cz), Vector3(0.62, 0.05, 3.6))
		b.box(panel, Vector3(x0 + sx, h - 0.075, cz), Vector3(0.44, 0.03, 3.4))
		lights.append(
			RoomProps.light(root, Vector3(x0 + sx, h - 0.9, cz), Color(0.8, 0.9, 1.0), 4.4, 12.0)
		)
	for fill: Vector2 in [
		Vector2(1.5, 1.5), Vector2(12.5, 1.5), Vector2(1.5, 8.5), Vector2(12.5, 8.5)
	]:
		lights.append(
			RoomProps.light(
				root, Vector3(x0 + fill.x, h - 1.0, z0 + fill.y), Color(0.82, 0.9, 1.0), 2.2, 8.0
			)
		)
	# Konzernplakate ohne Text.
	b.panel(
		RoomMats.picture("poster_a"),
		Vector3(x0 + inset + 0.03, 1.9, z0 + 5.0),
		Vector2(1, 0),
		1.3,
		1.8
	)
	b.panel(
		RoomMats.picture("poster_b"),
		Vector3(x0 + 1.4, 1.9, z1 - inset - 0.03),
		Vector2(0, -1),
		1.2,
		1.7
	)
	b.panel(
		RoomMats.picture("poster_b"),
		Vector3(x0 + 12.9, 1.9, z1 - inset - 0.03),
		Vector2(0, -1),
		1.2,
		1.7
	)
	# Spinde an der Ostwand.
	RoomKit.lockers(
		b, Vector3(x1 - inset - 0.27, 0.0, z0 + 5.0), -PI * 0.5, 5, Color(0.22, 0.27, 0.32)
	)
	# Südstreifen: Mattenstapel, Hantelablage mit Hanteln, Wasserkasten.
	var mats: Array[Color] = [
		Color(0.1, 0.1, 0.12),
		Color(0.45, 0.1, 0.08),
		Color(0.1, 0.1, 0.12),
		Color(0.15, 0.3, 0.5),
		Color(0.1, 0.1, 0.12)
	]
	for k: int in 5:
		b.box(
			RoomMats.flat(mats[k], 0.95),
			Vector3(x0 + 1.3, 0.07 + 0.14 * float(k), z0 + 0.95),
			Vector3(1.3, 0.13, 0.9),
			0.08 * float(k % 3 - 1)
		)
	for k2: int in 3:
		b.box(
			RoomMats.flat(mats[k2], 0.95),
			Vector3(x0 + 2.7, 0.07 + 0.14 * float(k2), z0 + 0.95),
			Vector3(1.3, 0.13, 0.9),
			0.05 * float(k2)
		)
	var rack: Material = RoomMats.flat(Color(0.12, 0.13, 0.15), 0.5, 0.5)
	var rz: float = z0 + 0.65
	for sx2: float in [-0.9, 0.9]:
		b.box(rack, Vector3(x0 + 4.7 + sx2, 0.45, rz), Vector3(0.06, 0.9, 0.5))
	b.box(rack, Vector3(x0 + 4.7, 0.4, rz), Vector3(1.8, 0.05, 0.5))
	b.box(rack, Vector3(x0 + 4.7, 0.78, rz), Vector3(1.8, 0.05, 0.5))
	var metal: Material = RoomMats.flat(Color(0.3, 0.32, 0.35), 0.35, 0.8)
	for k3: int in 6:
		var dx: float = x0 + 3.95 + 0.3 * float(k3)
		var big: float = 0.1 + 0.02 * float(k3 % 3)
		b.box(metal, Vector3(dx, 0.4 + 0.06 + 0.0, rz), Vector3(0.22, big, big))
		b.box(metal, Vector3(dx, 0.78 + 0.06, rz), Vector3(0.22, big, big))
	b.box(
		RoomMats.flat(Color(0.15, 0.4, 0.7), 0.3),
		Vector3(x0 + 6.0, 0.35, z0 + 0.5),
		Vector3(0.35, 0.7, 0.35)
	)
	# Boxsack an der Kette.
	var bag_at: Vector3 = Vector3(x1 - 1.4, 0.0, z0 + 8.8)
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
	for g: Rect2 in doors:
		RoomProps.door_mat(b, g, rect, Color(0.04, 0.04, 0.05))
