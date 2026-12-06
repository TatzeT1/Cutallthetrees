class_name RoomProps
extends RefCounted
## Fenster, Licht und Requisiten der Starträume (Stilblatt `docs/art/ref/raeume/stilblatt.png`),
## aus Kästen ([RoomBatch]) und wenigen Knoten (Lampenschirme, Sack). Hier: Verteilung auf die
## Looks, Fensterplätze, Lichter, Eingangsflur und Annahme-Raum; Werkstatt und Gym stehen in
## [RoomPropsWork]. Koordinaten sind Weltmeter; Kantenlage über [constant RoomLook.INSET].

const WOOD: Color = Color(0.3, 0.18, 0.09)
const STEEL: Color = Color(0.15, 0.17, 0.19)
const YELLOW: Color = Color(0.84, 0.66, 0.1)
const OLIVE: Color = Color(0.2, 0.27, 0.16)
const RED: Color = Color(0.62, 0.1, 0.08)


## Fensterplätze des Looks: {wall, mid (m entlang der Wand), w, sill, top}.
static func windows(look: String, rect: Rect2, h: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cx: float = rect.get_center().x
	match look:
		"foyer":
			out.append({"wall": "S", "mid": cx, "w": 4.0, "sill": 1.1, "top": minf(2.6, h - 0.5)})
		"intake":
			out.append(
				{"wall": "S", "mid": rect.position.x + 10.0, "w": 3.4, "sill": 1.0, "top": 2.8}
			)
		"workshop":
			out.append(
				{"wall": "N", "mid": rect.position.x + 14.0, "w": 3.6, "sill": 1.3, "top": 2.9}
			)
			out.append(
				{"wall": "N", "mid": rect.position.x + 32.0, "w": 3.6, "sill": 1.3, "top": 2.9}
			)
		"gym":
			out.append({"wall": "N", "mid": cx, "w": 5.0, "sill": 2.3, "top": minf(3.1, h - 0.3)})
	return out


## Requisiten und Lichter des Raums [param r]; gibt die Lichter zurück.
static func build(
	b: RoomBatch, root: Node3D, r: DefsBase.RoomDef, rect: Rect2, h: float, doors: Array[Rect2]
) -> Array[OmniLight3D]:
	var lights: Array[OmniLight3D] = []
	match r.look:
		"foyer":
			_foyer(b, rect, h, lights, root)
		"intake":
			_intake(b, root, r, rect, h, doors, lights)
		"workshop":
			RoomPropsWork.workshop(b, root, rect, h, lights)
		"gym":
			RoomPropsWork.gym(b, root, rect, h, lights)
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


# --- Eingangsflur ---------------------------------------------------------------------------


static func _foyer(
	b: RoomBatch, rect: Rect2, h: float, lights: Array[OmniLight3D], root: Node3D
) -> void:
	var inset: float = RoomLook.INSET
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	var cx: float = rect.get_center().x
	var dark: StandardMaterial3D = RoomMats.flat(Color(0.12, 0.14, 0.15), 0.6, 0.3)
	var panel: StandardMaterial3D = RoomMats.glow(Color(0.92, 1.0, 0.96), 1.5)
	for k: int in 3:
		var zz: float = lerpf(z0 + 4.0, z1 - 4.0, float(k) / 2.0)
		b.box(dark, Vector3(cx, h - 0.04, zz), Vector3(0.86, 0.05, 2.7))
		b.box(panel, Vector3(cx, h - 0.075, zz), Vector3(0.7, 0.03, 2.5))
	for zl: float in [z0 + 6.0, z1 - 6.0]:
		lights.append(light(root, Vector3(cx, h - 0.9, zl), Color(0.88, 1.0, 0.94), 2.6, 14.0))
	# Weltkarte an der Ostwand (Rahmen und Bild).
	var mz: float = z0 + 8.0
	b.box(dark, Vector3(x1 - inset - 0.03, 1.75, mz), Vector3(0.06, 1.5, 3.3))
	b.panel(
		RoomMats.picture("map"), Vector3(x1 - inset - 0.065, 1.75, mz), Vector2(-1, 0), 3.1, 1.3
	)
	# Aktenschränke und Feuerlöscher an der Westwand.
	var grey: StandardMaterial3D = RoomMats.flat(Color(0.36, 0.4, 0.4), 0.55, 0.25)
	for k2: int in 2:
		var cabz: float = z1 - 2.2 - float(k2) * 1.0
		b.box(grey, Vector3(x0 + inset + 0.36, 0.78, cabz), Vector3(0.7, 1.56, 0.92))
		for dy: float in [0.35, 0.8, 1.25]:
			b.box(dark, Vector3(x0 + inset + 0.72, dy, cabz), Vector3(0.03, 0.04, 0.4))
	b.box(
		RoomMats.flat(RED, 0.5),
		Vector3(x0 + inset + 0.1, 1.15, z0 + 12.5),
		Vector3(0.18, 0.5, 0.18)
	)
	b.box(dark, Vector3(x0 + inset + 0.1, 1.45, z0 + 12.5), Vector3(0.1, 0.1, 0.1))
	# Pinnwand mit Zetteln (kein lesbarer Text).
	b.box(
		RoomMats.flat(Color(0.42, 0.3, 0.16)),
		Vector3(x0 + inset + 0.03, 1.6, z0 + 15.5),
		Vector3(0.06, 1.0, 1.7)
	)
	var paper: StandardMaterial3D = RoomMats.flat(Color(0.88, 0.88, 0.8))
	for k3: int in 5:
		b.box(
			paper,
			Vector3(x0 + inset + 0.07, 1.45 + 0.28 * float(k3 % 2), z0 + 14.9 + 0.32 * float(k3)),
			Vector3(0.01, 0.25, 0.2)
		)
	# Bürostuhl am Kartentisch.
	_chair(b, Vector3(cx - 1.0, 0.0, z0 + 10.2), dark)


static func _chair(b: RoomBatch, at: Vector3, mat: Material) -> void:
	b.box(mat, at + Vector3(0, 0.5, 0), Vector3(0.52, 0.08, 0.52))
	b.box(mat, at + Vector3(0, 0.84, 0.25), Vector3(0.5, 0.55, 0.07))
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
	for k: int in 3:
		b.box(
			steel,
			Vector3(x0 + 5.0 + 5.0 * float(k), h - 0.18, rect.get_center().y),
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
	var rz: float = z0 + 5.0
	for dz: float in [-0.45, 0.45]:
		b.box(steel, Vector3(x0 + 13.0, 0.04, rz + dz), Vector3(11.0, 0.08, 0.08))
	for k2: int in 14:
		b.box(wood, Vector3(x0 + 7.6 + 0.8 * float(k2), 0.02, rz), Vector3(0.18, 0.04, 1.3))
	_lorry(b, Vector3(x0 + 11.0, 0.0, rz), steel, wood)
	# Stapel Rundholz in der Südostecke.
	for row: int in 3:
		for k3: int in 5 - row:
			b.box(
				wood,
				Vector3(
					x1 - 3.1,
					0.18 + 0.33 * float(row),
					z0 + inset + 0.5 + 0.37 * float(k3) + 0.18 * float(row)
				),
				Vector3(3.0, 0.34, 0.34)
			)
	# Bedienkasten an der Ostwand: Knöpfe und Warnschild.
	b.box(steel, Vector3(x1 - inset - 0.15, 1.15, z1 - 5.0), Vector3(0.3, 1.3, 1.0))
	b.box(yellow, Vector3(x1 - inset - 0.31, 1.5, z1 - 5.0), Vector3(0.02, 0.36, 0.7))
	b.box(
		RoomMats.glow(Color(0.2, 1.0, 0.35), 1.6),
		Vector3(x1 - inset - 0.31, 1.05, z1 - 5.3),
		Vector3(0.02, 0.1, 0.1)
	)
	b.box(
		RoomMats.glow(Color(1.0, 0.15, 0.1), 1.6),
		Vector3(x1 - inset - 0.31, 1.05, z1 - 4.7),
		Vector3(0.02, 0.1, 0.1)
	)
	# Geländer vor dem Fenster.
	var wx: float = x0 + 10.0
	for k4: int in 4:
		b.box(
			yellow,
			Vector3(wx - 2.1 + 1.4 * float(k4), 0.55, z0 + inset + 1.0),
			Vector3(0.07, 1.1, 0.07)
		)
	b.box(yellow, Vector3(wx, 1.05, z0 + inset + 1.0), Vector3(4.3, 0.07, 0.07))
	b.box(yellow, Vector3(wx, 0.55, z0 + inset + 1.0), Vector3(4.3, 0.06, 0.06))
	# Grüne Hängelampe über der Mitte und ein Fülllicht am Schacht.
	var cx: float = rect.get_center().x
	hanging_lamp(
		root,
		Vector3(cx, h - 0.05, rect.get_center().y),
		h - 3.6,
		Color(0.16, 0.42, 0.28),
		Color(0.8, 1.0, 0.85),
		0.55
	)
	lights.append(
		light(root, Vector3(cx, h - 1.6, rect.get_center().y), Color(0.78, 1.0, 0.84), 4.0, 18.0)
	)
	lights.append(
		light(root, Vector3(x0 + 4.0, h - 1.4, z1 - 5.0), Color(0.9, 1.0, 0.92), 2.6, 12.0)
	)


## Schwelle (Weltrechteck) knapp innerhalb des Raums vor dem Türfeld [param g].
static func _threshold(g: Rect2, rect: Rect2) -> Rect2:
	var inset: float = RoomLook.INSET
	var d: float = 0.55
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
