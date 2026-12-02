class_name ProtestSet
extends RefCounted
## Protest vor der Anlage (M6 Teil 2, Nacharbeit „Gegenwind-Look“): eine Gruppe einfacher
## Zivilfiguren mit Schildern aus schlichten Symbolen (Baum, durchgestrichene Kettensäge; kein
## Text, keine Organisation) steht vor dem Sichtschutzzaun des Konzerns. Die Pointe gehört dem
## Konzern: Auf dem Zaun steht „Wir hören zu.“, daneben ein PR-Pavillon mit Gratis-Kaffee und
## ein Mitarbeiter mit Klemmbrett. Ton-Regel: Die Protestierenden sind nicht der Gag, sie
## stehen ruhig und gleichwertig da, ohne Karikatur.
## Aufbau (lokal, +Z zum Publikum): Zaun bei z = -2,2, Figuren davor, Pavillon rechts. Kinder:
## `Person0..`, `Zaun`, `Pavillon`, `Sprecher`; die Ansicht spult die Figuren-Animation vor.

const PERSONS: int = 6
const FENCE_Z: float = -2.3
const FENCE_HALF: float = 5.0
const FENCE_COLOR: Color = Color(0.36, 0.52, 0.5)
const FENCE_TOP: Color = Color(0.28, 0.4, 0.4)
const BOARD: Color = Color(0.95, 0.92, 0.84)
const STICK: Color = Color(0.5, 0.36, 0.22)
const TREE_GREEN: Color = Color(0.25, 0.58, 0.28)
const TREE_BARK: Color = Color(0.4, 0.27, 0.17)
const SAW_DARK: Color = Color(0.2, 0.2, 0.22)
const NO_RED: Color = Color(0.86, 0.2, 0.18)
const TENT: Color = Color(0.9, 0.9, 0.86)
const TENT_ROOF: Color = Color(0.3, 0.55, 0.58)


static func _mesh(m: ToonMesh) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m.commit()
	mi.material_override = ToonMesh.material()
	return mi


static func _hash(seed_v: int, k: int) -> float:
	return float(ForestCells.hash32(seed_v * 131 + k) % 10000) / 10000.0


## Gesamter Satz für die Störung [param seed_v].
static func build(seed_v: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "ProtestSet"
	root.add_child(_fence())
	for k: int in PERSONS:
		var held: Node3D = _sign(k % 3) if k != 2 and k != 5 else null
		var p: Node3D = CrewFigures.civilian(k + seed_v, held)
		if p == null:
			continue
		p.name = "Person%d" % k
		var x: float = (float(k) - 2.5) * 1.35 + (_hash(seed_v, k) - 0.5) * 0.4
		p.position = Vector3(x, 0.0, -0.2 + float(k % 2) * 0.9 + _hash(seed_v, 9 + k) * 0.4)
		p.rotation.y = (_hash(seed_v, 20 + k) - 0.5) * 0.5
		CrewFigures.play(p, "Idle", 0.8 + _hash(seed_v, 30 + k) * 0.4)
		CrewFigures.advance(p, _hash(seed_v, 40 + k) * 2.0)
		root.add_child(p)
	root.add_child(_pavilion())
	var host: Node3D = CrewFigures.human(CrewPlan.Kind.SPOTTER, 4, true)
	if host != null:
		host.name = "Sprecher"
		host.position = Vector3(5.4, 0.0, 0.7)
		host.rotation.y = -0.5
		CrewFigures.play(host, "Idle")
		root.add_child(host)
	root.add_child(_barriers(seed_v))
	return root


## Schild an Stab (Meter-Maße, Ursprung auf Handhöhe, Stab entlang +Y, Brett vorn bei +Z);
## [param kind]:
## 0 Baum, 1 durchgestrichene Kettensäge, 2 zwei Bäume.
static func _sign(kind: int) -> Node3D:
	var m: ToonMesh = ToonMesh.new()
	m.tube(Vector3(0.0, -0.3, 0.0), Vector3(0.0, 0.8, 0.0), 0.02, 0.02, 6, STICK)
	var c: Vector3 = Vector3(0.0, 1.05, 0.0)
	m.box(c, Vector3(0.62, 0.5, 0.025), BOARD)
	var z: float = 0.02
	match kind:
		0:
			_tree(m, c + Vector3(0.0, -0.05, z), 1.0)
		1:
			m.disc(c + Vector3(0.0, 0.0, z), Vector3.BACK, 0.23, NO_RED, 14)
			m.disc(c + Vector3(0.0, 0.0, z + 0.004), Vector3.BACK, 0.18, BOARD, 14)
			m.box(c + Vector3(-0.02, -0.02, z + 0.01), Vector3(0.2, 0.08, 0.01), SAW_DARK)
			m.box(c + Vector3(0.1, -0.02, z + 0.01), Vector3(0.14, 0.03, 0.01), SAW_DARK)
			m.box(
				c + Vector3(0.0, 0.0, z + 0.02),
				Vector3(0.46, 0.05, 0.01),
				NO_RED,
				Basis(Vector3.BACK, deg_to_rad(-40.0))
			)
		_:
			_tree(m, c + Vector3(-0.14, -0.08, z), 0.7)
			_tree(m, c + Vector3(0.14, 0.0, z), 0.85)
	var mi: MeshInstance3D = _mesh(m)
	mi.name = "Sign"
	return mi


static func _tree(m: ToonMesh, at: Vector3, s: float) -> void:
	m.box(at + Vector3(0.0, -0.1 * s, 0.0), Vector3(0.05, 0.16, 0.01) * s, TREE_BARK)
	m.sphere(at + Vector3(0.0, 0.07 * s, 0.0), 0.15 * s, TREE_GREEN, 8, 5, Vector3(1.0, 1.0, 0.1))


## Sichtschutzzaun mit dem Konzern-Slogan (nur Zeichenkette aus der Übersetzung).
static func _fence() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Zaun"
	var m: ToonMesh = ToonMesh.new()
	var n: int = 8
	var w: float = FENCE_HALF * 2.0 / float(n)
	for k: int in n:
		var x: float = -FENCE_HALF + (float(k) + 0.5) * w
		var col: Color = FENCE_COLOR.lightened(0.04 * float(k % 2))
		m.box(Vector3(x, 1.5, FENCE_Z), Vector3(w - 0.04, 3.0, 0.08), col)
	m.box(Vector3(0.0, 3.04, FENCE_Z), Vector3(FENCE_HALF * 2.0 + 0.2, 0.1, 0.14), FENCE_TOP)
	for k: int in n + 1:
		var x: float = -FENCE_HALF + float(k) * w
		m.box(Vector3(x, 1.55, FENCE_Z + 0.03), Vector3(0.12, 3.1, 0.16), FENCE_TOP)
	m.box(Vector3(0.0, 2.6, FENCE_Z + 0.05), Vector3(4.5, 0.95, 0.03), FENCE_TOP)
	m.box(Vector3(0.0, 2.6, FENCE_Z + 0.07), Vector3(4.3, 0.75, 0.03), BOARD)
	root.add_child(_mesh(m))
	var label: Label3D = Label3D.new()
	label.name = "Slogan"
	label.text = TranslationServer.translate("INC_PROTEST_SLOGAN")
	label.position = Vector3(0.0, 2.6, FENCE_Z + 0.1)
	label.pixel_size = 0.0045
	label.font_size = 80
	label.outline_size = 0
	label.modulate = Color(0.15, 0.3, 0.32)
	label.width = 900.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.shaded = false
	root.add_child(label)
	return root


## PR-Pavillon: Zeltdach, Tisch mit Kaffeekanne und Bechern, Pfosten.
static func _pavilion() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Pavillon"
	root.position = Vector3(6.6, 0.0, -0.9)
	var m: ToonMesh = ToonMesh.new()
	for sx: float in [-1.1, 1.1]:
		for sz: float in [-0.8, 0.8]:
			m.tube(Vector3(sx, 0.0, sz), Vector3(sx, 2.3, sz), 0.04, 0.04, 6, SAW_DARK)
	var roof: Array[Vector3] = [
		Vector3(-1.35, 2.3, -1.05),
		Vector3(1.35, 2.3, -1.05),
		Vector3(1.35, 2.3, 1.05),
		Vector3(-1.35, 2.3, 1.05)
	]
	m.prism(roof, Vector3(0.0, 0.45, 0.0), 0.55, TENT_ROOF)
	m.box(Vector3(0.0, 2.35, 1.05), Vector3(2.7, 0.22, 0.03), TENT)
	m.box(Vector3(0.0, 0.75, 0.0), Vector3(1.9, 0.08, 0.7), TENT)
	m.box(Vector3(0.0, 0.37, 0.0), Vector3(1.8, 0.74, 0.62), TENT_ROOF.darkened(0.1))
	m.tube(
		Vector3(-0.5, 0.79, 0.0), Vector3(-0.5, 1.25, 0.0), 0.15, 0.15, 10, Color(0.75, 0.78, 0.8)
	)
	m.sphere(Vector3(-0.5, 1.28, 0.0), 0.15, Color(0.75, 0.78, 0.8), 8, 4, Vector3(1.0, 0.4, 1.0))
	m.box(Vector3(-0.35, 0.95, 0.12), Vector3(0.07, 0.04, 0.05), NO_RED)
	for k: int in 5:
		m.tube(
			Vector3(0.1 + float(k) * 0.17, 0.79, 0.1),
			Vector3(0.1 + float(k) * 0.17, 0.89, 0.1),
			0.04,
			0.03,
			6,
			BOARD
		)
	root.add_child(_mesh(m))
	return root


## Absperrgitter an den Seiten und Hütchen (die Zufahrt bleibt dahinter sichtbar blockiert).
static func _barriers(seed_v: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Absperrung"
	var m: ToonMesh = ToonMesh.new()
	for s: int in 2:
		var x: float = -4.9 if s == 0 else 4.2
		for r: int in 5:
			var col: Color = Color(0.95, 0.28, 0.22) if r % 2 == 0 else Color(0.97, 0.95, 0.9)
			m.box(Vector3(x + float(r) * 0.2 - 0.4, 0.8, 1.9), Vector3(0.2, 0.28, 0.06), col)
		m.box(Vector3(x - 0.5, 0.42, 1.9), Vector3(0.07, 0.84, 0.35), SAW_DARK)
		m.box(Vector3(x + 0.5, 0.42, 1.9), Vector3(0.07, 0.84, 0.35), SAW_DARK)
	for k: int in 3:
		var cx: float = (float(k) - 1.0) * 1.6 + (_hash(seed_v, k) - 0.5) * 0.3
		var cz: float = 2.8 + _hash(seed_v, 8 + k) * 0.5
		m.prism(
			[
				Vector3(cx - 0.15, 0.0, cz - 0.15),
				Vector3(cx + 0.15, 0.0, cz - 0.15),
				Vector3(cx + 0.15, 0.0, cz + 0.15),
				Vector3(cx - 0.15, 0.0, cz + 0.15)
			],
			Vector3(0.0, 0.55, 0.0),
			0.3,
			Color(1.0, 0.5, 0.15)
		)
	root.add_child(_mesh(m))
	return root
