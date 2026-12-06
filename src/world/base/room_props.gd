class_name RoomProps
extends RefCounted
## Fenster, Licht und Requisiten der Starträume (Stilblatt `docs/art/ref/raeume/stilblatt.png`),
## aus Kästen ([RoomBatch]) und wenigen Knoten (Lampenschirme, Sack). Hier: Verteilung auf die
## Looks, Fensterplätze, Lichter, Eingangsflur und Annahme-Raum; Werkstatt und Gym stehen in
## [RoomPropsWork]. Kleinkram kommt aus [RoomKit]. Koordinaten sind Weltmeter; Kantenlage über
## [constant RoomLook.INSET]. Die Räume sind klein (Flur 10 x 8 m) und dicht gestellt.

const WOOD: Color = Color(0.3, 0.18, 0.09)
const STEEL: Color = Color(0.15, 0.17, 0.19)
const YELLOW: Color = Color(0.84, 0.66, 0.1)
const OLIVE: Color = Color(0.2, 0.27, 0.16)
const RED: Color = Color(0.62, 0.1, 0.08)


## Fensterplätze des Looks: {wall, mid (m entlang der Wand), w, sill, top, free}. `free` ist der
## freie Außenraum hinter der Wand (m, 5 bis 15) für spätere 3D-Bäume ([RoomLook] setzt dort den
## Knoten `outside_anchor`).
static func windows(look: String, rect: Rect2, h: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	match look:
		"foyer":
			out.append(
				{"wall": "E", "mid": z0 + 5.1, "w": 5.4, "sill": 1.0, "top": 2.6, "free": 15.0}
			)
		"intake":
			out.append(
				{"wall": "S", "mid": x0 + 5.0, "w": 7.0, "sill": 1.0, "top": 3.0, "free": 6.0}
			)
		"workshop":
			out.append(
				{"wall": "W", "mid": z0 + 13.0, "w": 5.4, "sill": 1.2, "top": 2.9, "free": 15.0}
			)
			out.append(
				{"wall": "W", "mid": z0 + 4.6, "w": 5.0, "sill": 1.2, "top": 2.9, "free": 15.0}
			)
		"gym":
			out.append(
				{
					"wall": "N",
					"mid": x0 + 7.0,
					"w": 9.0,
					"sill": 2.0,
					"top": minf(3.1, h - 0.3),
					"free": 15.0
				}
			)
	return out


## Requisiten und Lichter des Raums [param r]; gibt die Lichter zurück.
static func build(
	b: RoomBatch, root: Node3D, r: DefsBase.RoomDef, rect: Rect2, h: float, doors: Array[Rect2]
) -> Array[OmniLight3D]:
	var lights: Array[OmniLight3D] = []
	match r.look:
		"foyer":
			_foyer(b, rect, h, lights, root, doors)
		"intake":
			_intake(b, root, r, rect, h, doors, lights)
		"workshop":
			RoomPropsWork.workshop(b, root, rect, h, lights, doors)
		"gym":
			RoomPropsWork.gym(b, root, rect, h, lights, doors)
	return lights


# --- Bausteine ------------------------------------------------------------------------------


static func light(
	root: Node3D, pos: Vector3, color: Color, energy: float, range_m: float
) -> OmniLight3D:
	var l: OmniLight3D = OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	l.set_meta("base_energy", energy)
	l.set_meta("base_color", color)
	l.add_to_group(RoomLook.LAMP_GROUP)
	root.add_child(l)
	return l


## Hängelampe: Schnur, Kegelschirm und leuchtende Birne.
static func hanging_lamp(
	root: Node3D, pos: Vector3, drop: float, shade: Color, glow: Color, radius: float
) -> void:
	var cord: BoxMesh = BoxMesh.new()
	cord.size = Vector3(0.03, drop, 0.03)
	cord.material = RoomMats.flat(Color(0.05, 0.05, 0.05))
	var n: MeshInstance3D = MeshInstance3D.new()
	n.mesh = cord
	n.position = pos - Vector3(0.0, drop * 0.5, 0.0)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(n)
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = radius * 0.22
	cone.bottom_radius = radius
	cone.height = radius * 0.8
	cone.radial_segments = 12
	cone.rings = 1
	cone.material = RoomMats.flat(shade, 0.6, 0.3)
	var s: MeshInstance3D = MeshInstance3D.new()
	s.mesh = cone
	s.position = pos - Vector3(0.0, drop + radius * 0.4, 0.0)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(s)
	var bulb: SphereMesh = SphereMesh.new()
	bulb.radius = radius * 0.28
	bulb.height = radius * 0.56
	bulb.radial_segments = 8
	bulb.rings = 4
	bulb.material = RoomMats.glow(glow, 2.2)
	var bn: MeshInstance3D = MeshInstance3D.new()
	bn.mesh = bulb
	bn.position = pos - Vector3(0.0, drop + radius * 0.75, 0.0)
	bn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bn)


## Fußmatte vor einer Tür: dunkle flache Matte im Raum vor dem Türfeld [param g].
static func door_mat(b: RoomBatch, g: Rect2, rect: Rect2, col: Color) -> void:
	var s: Rect2 = _threshold(g, rect, 1.1)
	if s.has_area():
		b.slab(RoomMats.flat(col, 1.0), s, 0.012, true)


# --- Eingangsflur ---------------------------------------------------------------------------


static func _foyer(
	b: RoomBatch,
	rect: Rect2,
	h: float,
	lights: Array[OmniLight3D],
	root: Node3D,
	doors: Array[Rect2]
) -> void:
	var inset: float = RoomLook.INSET
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	var mid: float = rect.get_center().y
	var dark: StandardMaterial3D = RoomMats.flat(Color(0.12, 0.14, 0.15), 0.6, 0.3)
	var grey: StandardMaterial3D = RoomMats.flat(Color(0.36, 0.4, 0.4), 0.55, 0.25)
	var panel: StandardMaterial3D = RoomMats.glow(Color(0.92, 1.0, 0.96), 1.5)
	# Leuchtstoffplatten.
	for sx: float in [2.8, 7.2]:
		b.box(dark, Vector3(x0 + sx, h - 0.04, mid), Vector3(2.7, 0.05, 0.86))
		b.box(panel, Vector3(x0 + sx, h - 0.075, mid), Vector3(2.5, 0.03, 0.7))
		lights.append(light(root, Vector3(x0 + sx, h - 0.9, mid), Color(0.88, 1.0, 0.94), 2.4, 9.0))
	lights.append(
		light(root, Vector3(x0 + 5.0, h - 1.2, z0 + 1.4), Color(0.95, 0.98, 0.9), 1.4, 7.0)
	)
	# Südwand: Kaffeeautomat, Wasserspender, Weltkarte, Pflanze.
	var sz: float = z0 + inset
	b.box(dark, Vector3(x0 + 0.85, 0.9, sz + 0.37), Vector3(0.9, 1.8, 0.7))
	b.box(grey, Vector3(x0 + 0.85, 1.3, sz + 0.74), Vector3(0.78, 0.5, 0.02))
	b.box(
		RoomMats.glow(Color(0.4, 0.9, 1.0), 1.4),
		Vector3(x0 + 0.85, 1.45, sz + 0.76),
		Vector3(0.4, 0.1, 0.01)
	)
	b.box(RoomMats.flat(RED, 0.5), Vector3(x0 + 0.5, 1.2, sz + 0.76), Vector3(0.08, 0.08, 0.01))
	b.box(
		RoomMats.flat(Color(0.03, 0.03, 0.04)),
		Vector3(x0 + 0.85, 0.85, sz + 0.74),
		Vector3(0.4, 0.34, 0.03)
	)
	b.box(
		RoomMats.flat(Color(0.92, 0.92, 0.9), 0.4),
		Vector3(x0 + 0.85, 0.82, sz + 0.76),
		Vector3(0.1, 0.1, 0.1)
	)
	b.box(grey, Vector3(x0 + 1.75, 0.5, sz + 0.24), Vector3(0.38, 1.0, 0.38))
	b.box(
		RoomMats.flat(Color(0.5, 0.75, 0.95), 0.2),
		Vector3(x0 + 1.75, 1.25, sz + 0.24),
		Vector3(0.3, 0.42, 0.3)
	)
	b.box(dark, Vector3(x0 + 4.3, 1.9, sz + 0.03), Vector3(3.3, 1.5, 0.06))
	b.panel(RoomMats.picture("map"), Vector3(x0 + 4.3, 1.9, sz + 0.065), Vector2(0, 1), 3.1, 1.3)
	RoomKit.plant(b, Vector3(x0 + 5.45, 0.0, sz + 0.4), 1.15)
	# Westwand: Stempeluhr, Kartenfach, Garderobe mit Mänteln.
	var wx: float = x0 + inset
	b.box(dark, Vector3(wx + 0.12, 1.35, z0 + 0.8), Vector3(0.24, 0.46, 0.3))
	b.box(
		RoomMats.glow(Color(0.95, 0.9, 0.7), 1.0),
		Vector3(wx + 0.25, 1.45, z0 + 0.8),
		Vector3(0.01, 0.16, 0.16)
	)
	b.box(
		RoomMats.flat(Color(0.85, 0.85, 0.8)),
		Vector3(wx + 0.25, 1.2, z0 + 0.8),
		Vector3(0.01, 0.05, 0.2)
	)
	b.box(grey, Vector3(wx + 0.07, 1.35, z0 + 1.45), Vector3(0.14, 0.5, 0.3))
	for k: int in 5:
		var card: Color = Color(0.85, 0.85, 0.78) if k % 2 == 0 else Color(0.9, 0.78, 0.4)
		b.box(
			RoomMats.flat(card),
			Vector3(wx + 0.16, 1.2 + 0.09 * float(k), z0 + 1.45),
			Vector3(0.02, 0.07, 0.22)
		)
	var gz: float = z0 + 6.9
	b.box(
		RoomMats.flat(Color(0.3, 0.2, 0.12)), Vector3(wx + 0.03, 1.75, gz), Vector3(0.06, 0.18, 1.5)
	)
	b.box(
		RoomMats.flat(Color(0.3, 0.2, 0.12)), Vector3(wx + 0.2, 2.15, gz), Vector3(0.4, 0.05, 1.5)
	)
	var coat_cols: Array[Color] = [
		Color(0.16, 0.2, 0.26), Color(0.4, 0.3, 0.2), Color(0.12, 0.12, 0.14), Color(0.3, 0.12, 0.1)
	]
	for k2: int in 4:
		var cz: float = gz - 0.55 + 0.37 * float(k2)
		b.box(
			RoomMats.flat(Color(0.6, 0.6, 0.6), 0.3, 0.8),
			Vector3(wx + 0.1, 1.7, cz),
			Vector3(0.08, 0.03, 0.03)
		)
		b.box(
			RoomMats.flat(coat_cols[k2], 0.95), Vector3(wx + 0.17, 1.2, cz), Vector3(0.16, 1.0, 0.3)
		)
	b.box(grey, Vector3(wx + 0.3, 0.12, gz), Vector3(0.5, 0.06, 1.2))
	# Ostwand: Wartebank unter dem Fenster mit Kissen, Papierkorb.
	var ex: float = x1 - inset
	b.box(dark, Vector3(ex - 0.28, 0.4, z0 + 5.1), Vector3(0.5, 0.06, 2.3))
	for sgn: float in [-1.0, 1.0]:
		b.box(dark, Vector3(ex - 0.28, 0.2, z0 + 5.1 + sgn * 1.05), Vector3(0.4, 0.4, 0.06))
	b.box(
		RoomMats.flat(Color(0.2, 0.36, 0.38), 0.9),
		Vector3(ex - 0.3, 0.46, z0 + 4.7),
		Vector3(0.4, 0.06, 0.8)
	)
	b.box(grey, Vector3(ex - 0.25, 0.22, z0 + 7.4), Vector3(0.3, 0.44, 0.3))
	# Nordwand: Feuerlöscher und Hinweisschild neben der Gym-Tür.
	var nz: float = z1 - inset
	RoomKit.extinguisher(b, Vector3(x0 + 5.5, 1.1, nz - 0.2), PI)
	b.box(
		RoomMats.flat(Color(0.2, 0.55, 0.3), 0.5),
		Vector3(x0 + 5.5, 2.5, nz - 0.03),
		Vector3(0.5, 0.18, 0.03)
	)
	# Bürostuhl am Kartentisch (Tisch steht an der Nordwand).
	_chair(b, Vector3(x0 + 3.6, 0.0, z0 + 5.4), dark, -1.0)
	_chair(b, Vector3(x0 + 4.7, 0.0, z0 + 5.5), dark, -1.0)
	# Matten vor den Türen.
	for g: Rect2 in doors:
		door_mat(b, g, rect, Color(0.07, 0.08, 0.08))


static func _chair(b: RoomBatch, at: Vector3, mat: Material, facing: float = 1.0) -> void:
	b.box(mat, at + Vector3(0, 0.5, 0), Vector3(0.52, 0.08, 0.52))
	b.box(mat, at + Vector3(0, 0.84, -0.25 * facing), Vector3(0.5, 0.55, 0.07))
	b.box(mat, at + Vector3(0, 0.25, 0), Vector3(0.07, 0.4, 0.07))
	b.box(mat, at + Vector3(0, 0.04, 0), Vector3(0.6, 0.05, 0.08))
	b.box(mat, at + Vector3(0, 0.04, 0), Vector3(0.08, 0.05, 0.6))


# --- Annahme-Raum ---------------------------------------------------------------------------


static func _intake(
	b: RoomBatch,
	root: Node3D,
	r: DefsBase.RoomDef,
	rect: Rect2,
	h: float,
	doors: Array[Rect2],
	lights: Array[OmniLight3D]
) -> void:
	var inset: float = RoomLook.INSET
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	var steel: StandardMaterial3D = RoomMats.flat(STEEL, 0.5, 0.4)
	var hazard: StandardMaterial3D = RoomMats.tiled("hazard", 2)
	var yellow: StandardMaterial3D = RoomMats.flat(YELLOW, 0.5)
	var wood: StandardMaterial3D = RoomMats.tiled("beam", 2)
	# Träger unter der Decke.
	for gx: float in [4.4, 6.8, 9.2]:
		b.box(
			steel,
			Vector3(x0 + gx, h - 0.18, rect.get_center().y),
			Vector3(0.3, 0.36, rect.size.y - 0.5)
		)
	# Sicherheitsstreifen um den Schacht und vor den Türen.
	for f: DefsBase.FixedDef in r.fixed:
		if f.id != "chute":
			continue
		var cr: Rect2 = FactoryWorks.rect_world(f.rect.position.x, f.rect.position.y, f.rect.size)
		var g: Rect2 = cr.grow(0.9)
		var t: float = 0.4
		for strip: Rect2 in [
			Rect2(g.position.x, g.position.y, g.size.x, t),
			Rect2(g.position.x, g.end.y - t, g.size.x, t),
			Rect2(g.position.x, g.position.y, t, g.size.y),
			Rect2(g.end.x - t, g.position.y, t, g.size.y),
		]:
			var clipped: Rect2 = strip.intersection(rect.grow(-inset))
			if clipped.has_area():
				b.slab(hazard, clipped, 0.012, true)
	for g2: Rect2 in doors:
		var s: Rect2 = _threshold(g2, rect)
		if s.has_area():
			b.slab(hazard, s, 0.012, true)
	# Lore auf Schienen mit Holz.
	var rz: float = z0 + 9.3
	for dz: float in [-0.45, 0.45]:
		b.box(steel, Vector3(x0 + 7.9, 0.04, rz + dz), Vector3(5.0, 0.08, 0.08))
	for k2: int in 7:
		b.box(wood, Vector3(x0 + 5.6 + 0.7 * float(k2), 0.02, rz), Vector3(0.18, 0.04, 1.3))
	_lorry(b, Vector3(x0 + 7.5, 0.0, rz), steel, wood)
	# Rundholz an der Nordwand (Querstapel), dazu ein Stapel Schnittholz.
	RoomKit.log_stack(b, Vector3(x0 + 7.3, 0.0, z1 - inset - 0.5), 0.0, 4.6, 3)
	RoomKit.log_stack(b, Vector3(x0 + 7.3, 0.0, z1 - inset - 1.4), 0.0, 3.6, 2)
	for k3: int in 5:
		b.box(
			RoomMats.flat(RoomKit.PLANK, 0.9),
			Vector3(x0 + 2.0, 0.07 + 0.09 * float(k3), z1 - inset - 0.45),
			Vector3(0.9, 0.08, 1.4),
			0.12 * float(k3 % 2)
		)
	# Paletten und Kisten: Südostecke und Südwestecke.
	RoomKit.pallet(b, Vector3(x1 - 1.1, 0.0, z0 + 0.9), 0.0)
	RoomKit.pallet(b, Vector3(x1 - 1.1, 0.0, z0 + 0.9), 0.0, 0.13)
	RoomKit.crate(b, Vector3(x1 - 1.3, 0.26, z0 + 0.9), Vector3(0.7, 0.5, 0.6), 0.2)
	RoomKit.crate(
		b,
		Vector3(x1 - 0.8, 0.26, z0 + 0.95),
		Vector3(0.5, 0.4, 0.5),
		-0.3,
		RoomKit.CRATE.darkened(0.2)
	)
	RoomKit.pallet(b, Vector3(x0 + 1.0, 0.0, z0 + 1.0), 0.2)
	for k4: int in 4:
		RoomKit.sack(
			b,
			Vector3(
				x0 + 0.75 + 0.45 * float(k4 % 2), 0.1 + 0.22 * floorf(float(k4) * 0.5), z0 + 1.0
			),
			0.3 * float(k4)
		)
	# Kistenstapel und Leitkegel an der Südwand und am Schacht.
	RoomKit.crate(b, Vector3(x0 + 7.6, 0.0, z0 + 0.75), Vector3(0.8, 0.55, 0.6), 0.1)
	RoomKit.crate(
		b,
		Vector3(x0 + 7.55, 0.55, z0 + 0.75),
		Vector3(0.6, 0.45, 0.5),
		-0.15,
		RoomKit.CRATE.darkened(0.2)
	)
	for k7: int in 3:
		b.box(
			RoomMats.flat(Color(0.9, 0.4, 0.08), 0.6),
			Vector3(x0 + 4.6 + 0.35 * float(k7), 0.2, z0 + 6.7),
			Vector3(0.2, 0.4, 0.2),
			0.3
		)
		b.box(
			RoomMats.flat(Color(0.9, 0.9, 0.85), 0.6),
			Vector3(x0 + 4.6 + 0.35 * float(k7), 0.25, z0 + 6.7),
			Vector3(0.21, 0.07, 0.21),
			0.3
		)
	# Fässer und Kanister an der Ostwand.
	RoomKit.barrel(b, Vector3(x1 - 0.7, 0.0, z0 + 6.6), Color(0.15, 0.3, 0.55))
	RoomKit.barrel(b, Vector3(x1 - 0.7, 0.0, z0 + 7.3), Color(0.15, 0.3, 0.55))
	RoomKit.barrel(b, Vector3(x1 - 1.3, 0.0, z0 + 6.9), Color(0.7, 0.3, 0.1))
	RoomKit.jerrycan(b, Vector3(x1 - 0.5, 0.0, z0 + 8.0), 0.4, Color(0.7, 0.55, 0.1))
	# Bedienkasten an der Ostwand: Knöpfe und Warnschild; Feuerlöscher.
	b.box(steel, Vector3(x1 - inset - 0.15, 1.15, z0 + 10.0), Vector3(0.3, 1.3, 1.0))
	b.box(yellow, Vector3(x1 - inset - 0.31, 1.5, z0 + 10.0), Vector3(0.02, 0.36, 0.7))
	b.box(
		RoomMats.glow(Color(0.2, 1.0, 0.35), 1.6),
		Vector3(x1 - inset - 0.31, 1.05, z0 + 9.7),
		Vector3(0.02, 0.1, 0.1)
	)
	b.box(
		RoomMats.glow(Color(1.0, 0.15, 0.1), 1.6),
		Vector3(x1 - inset - 0.31, 1.05, z0 + 10.3),
		Vector3(0.02, 0.1, 0.1)
	)
	RoomKit.extinguisher(b, Vector3(x1 - inset - 0.1, 1.1, z0 + 11.2), -PI * 0.5)
	# Kabel: rotes Kabel vom Schacht an der Wand zum Bedienkasten, Kabeltrasse und hängende Kabel.
	var up: Array[Vector3] = [
		Vector3(x1 - 0.55, 0.03, z0 + 6.6),
		Vector3(x1 - 0.55, 0.03, z0 + 9.9),
		Vector3(x1 - inset - 0.3, 0.03, z0 + 9.9),
		Vector3(x1 - inset - 0.3, 0.5, z0 + 9.9),
	]
	RoomKit.cable(b, up, 0.07, Color(0.5, 0.08, 0.06))
	b.box(steel, Vector3(x0 + 6.0, h - 0.5, z0 + 8.0), Vector3(7.0, 0.05, 0.3))
	for k5: int in 4:
		var hang: Array[Vector3] = [
			Vector3(x0 + 3.0 + 1.8 * float(k5), h - 0.5, z0 + 7.9),
			Vector3(x0 + 3.0 + 1.8 * float(k5), h - 1.0 - 0.15 * float(k5 % 2), z0 + 7.9),
		]
		RoomKit.cable(b, hang, 0.04)
	# Geländer vor dem Fenster.
	var wx: float = x0 + 5.0
	for k6: int in 6:
		b.box(
			yellow,
			Vector3(wx - 3.0 + 1.2 * float(k6), 0.55, z0 + inset + 1.0),
			Vector3(0.07, 1.1, 0.07)
		)
	b.box(yellow, Vector3(wx, 1.05, z0 + inset + 1.0), Vector3(6.3, 0.07, 0.07))
	b.box(yellow, Vector3(wx, 0.55, z0 + inset + 1.0), Vector3(6.3, 0.06, 0.06))
	# Grüne Hängelampe über der Mitte und Fülllichter.
	hanging_lamp(
		root,
		Vector3(x0 + 6.0, h - 0.05, z0 + 5.5),
		h - 3.3,
		Color(0.16, 0.42, 0.28),
		Color(0.8, 1.0, 0.85),
		0.55
	)
	lights.append(
		light(root, Vector3(x0 + 6.0, h - 1.4, z0 + 5.5), Color(0.78, 1.0, 0.84), 4.2, 14.0)
	)
	lights.append(
		light(root, Vector3(x0 + 2.6, h - 1.2, z0 + 9.5), Color(0.9, 1.0, 0.92), 3.0, 10.0)
	)
	lights.append(
		light(root, Vector3(x0 + 8.0, h - 1.2, z0 + 10.2), Color(0.9, 1.0, 0.92), 2.4, 9.0)
	)
	lights.append(
		light(root, Vector3(x0 + 5.0, h - 1.0, z0 + 1.8), Color(0.95, 1.0, 0.9), 1.8, 7.0)
	)


## Schwelle (Weltrechteck) knapp innerhalb des Raums vor dem Türfeld [param g], Tiefe [param d].
static func _threshold(g: Rect2, rect: Rect2, d: float = 0.55) -> Rect2:
	var inset: float = RoomLook.INSET
	var c: Vector2 = rect.get_center()
	if g.size.x < g.size.y:
		# Tür in einer West- oder Ostwand.
		if absf(g.get_center().x - rect.position.x) < 2.5:
			return Rect2(rect.position.x + inset, g.position.y, d, g.size.y)
		if absf(g.get_center().x - rect.end.x) < 2.5:
			return Rect2(rect.end.x - inset - d, g.position.y, d, g.size.y)
		return Rect2()
	if absf(g.get_center().y - rect.position.y) < 2.5 and c.y > g.get_center().y:
		return Rect2(g.position.x, rect.position.y + inset, g.size.x, d)
	if absf(g.get_center().y - rect.end.y) < 2.5 and c.y < g.get_center().y:
		return Rect2(g.position.x, rect.end.y - inset - d, g.size.x, d)
	return Rect2()


static func _lorry(b: RoomBatch, at: Vector3, steel: Material, wood: Material) -> void:
	var body: StandardMaterial3D = RoomMats.flat(Color(0.2, 0.27, 0.3), 0.55, 0.3)
	b.box(body, at + Vector3(0, 0.62, 0), Vector3(1.7, 0.5, 1.0))
	for sz: float in [-0.5, 0.5]:
		b.box(steel, at + Vector3(0, 0.9, sz), Vector3(1.74, 0.1, 0.06))
	for sx: float in [-0.85, 0.85]:
		b.box(steel, at + Vector3(sx, 0.9, 0), Vector3(0.06, 0.1, 1.0))
	for wx: float in [-0.55, 0.55]:
		for wz: float in [-0.45, 0.45]:
			b.box(steel, at + Vector3(wx, 0.2, wz), Vector3(0.34, 0.34, 0.1))
	for k: int in 4:
		b.box(wood, at + Vector3(0.0, 1.0, -0.36 + 0.24 * float(k)), Vector3(1.5, 0.22, 0.22))
	for k2: int in 3:
		b.box(wood, at + Vector3(0.0, 1.2, -0.24 + 0.24 * float(k2)), Vector3(1.5, 0.22, 0.22))
