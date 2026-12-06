class_name CasinoTable
extends Node3D
## Spieltisch des Kasinos aus Primitiven (Roulette mit Rad und Zahlenfeld, Blackjack mit
## Halbrund-Filz, Wettkreisen und Kartenschuh) samt Croupier ([CasinoDealer]) dahinter. Der
## Ursprung ist die Mitte der festen Fläche, die Front zeigt nach −Z (zum Spieler), der Croupier
## steht bei +Z. Beantwortet die Blickprüfung ([method ray_hit]) und liefert das Hindernis.

const WOOD: Color = Color(0.2, 0.1, 0.06)
const FELT: Color = Color(0.05, 0.3, 0.17)
const GOLD: Color = Color(0.85, 0.65, 0.22)
const RED: Color = Color(0.7, 0.08, 0.1)
const BLACK: Color = Color(0.06, 0.06, 0.07)
## Tischplatte: Breite (x), Tiefe (z), Höhe (y) und Mitte der Tiefe (z, Richtung Spieler).
const TOP_W: float = 3.2
const TOP_D: float = 1.7
const TOP_H: float = 0.92
const TOP_Z: float = -0.55
const DEALER_Z: float = 1.05

var id: String = ""
var dealer: CasinoDealer = null
## Hüllquader im Koordinatensystem des Tischs (für die Blickprüfung).
var box: AABB = AABB(Vector3(-TOP_W * 0.5, 0.0, TOP_Z - TOP_D * 0.5), Vector3(TOP_W, 1.3, TOP_D))


## Baut den Tisch [param p_id] ([constant CasinoLayout.ROULETTE] oder [constant
## CasinoLayout.BLACKJACK]) an [param at] (x, z in Basis-Koordinaten) mit Drehung [param yaw].
func build(p_id: String, at: Vector2, yaw: float) -> void:
	id = p_id
	name = "Table_" + p_id
	position = Vector3(at.x, 0.0, at.y)
	rotation.y = yaw
	_box(Vector3(0.0, TOP_H * 0.5 - 0.02, TOP_Z), Vector3(TOP_W, TOP_H - 0.04, TOP_D), WOOD)
	_box(Vector3(0.0, TOP_H - 0.01, TOP_Z), Vector3(TOP_W + 0.12, 0.05, TOP_D + 0.12), GOLD * 0.55)
	_box(Vector3(0.0, TOP_H + 0.02, TOP_Z), Vector3(TOP_W - 0.14, 0.03, TOP_D - 0.14), FELT)
	if p_id == CasinoLayout.ROULETTE:
		_roulette()
	else:
		_blackjack()
	dealer = CasinoDealer.new()
	dealer.position = Vector3(0.0, 0.0, DEALER_Z)
	add_child(dealer)
	dealer.build()
	_props()


## Requisiten des Croupiers auf der Tischkante an seiner Seite (Modelle des Pakets Dealer):
## Kartenschuh nur am Blackjack-Tisch, Espresso-Stapel und Energy-Dosen an beiden.
func _props() -> void:
	var y: float = TOP_H + 0.03
	var z: float = TOP_Z + TOP_D * 0.5 - 0.2
	if id == CasinoLayout.BLACKJACK:
		_prop("dealer_card_shoe", Vector3(0.55, y, z), PI)
	_prop("dealer_espresso_stack", Vector3(-1.25, y, z), 0.4)
	_prop("dealer_energy_cans", Vector3(-1.0, y, z + 0.05), -0.3)


func _prop(model: String, at: Vector3, yaw: float) -> void:
	var n: Node3D = CasinoDealer.load_model(CasinoDealer.DIR + model + ".glb", model)
	if n == null:
		return
	n.position = at
	n.rotation.y = yaw
	add_child(n)


## Abstand (m) auf dem Blickstrahl bis zum Tisch; −1 ohne Treffer ([method BaseModels.ray_box]).
func ray_hit(from: Vector3, dir: Vector3, max_t: float) -> float:
	return BaseModels.ray_box(self, box, from, dir, max_t)


func _roulette() -> void:
	# Rad am Kopf des Tischs: Holzschale, roter und schwarzer Ring, goldene Nabe.
	var wheel: Vector3 = Vector3(-0.95, TOP_H + 0.05, TOP_Z + 0.2)
	_cyl(wheel, 0.56, 0.08, WOOD * 1.3)
	_cyl(wheel + Vector3(0.0, 0.05, 0.0), 0.46, 0.04, RED)
	_cyl(wheel + Vector3(0.0, 0.07, 0.0), 0.34, 0.04, BLACK)
	_cyl(wheel + Vector3(0.0, 0.09, 0.0), 0.2, 0.04, GOLD)
	_cyl(wheel + Vector3(0.0, 0.14, 0.0), 0.04, 0.1, GOLD)
	# Zahlenfeld: 12 Spalten, 3 Reihen, rot/schwarz wie im Rad.
	var reds: PackedInt32Array = CasinoRoulette.REDS
	for n: int in range(1, 37):
		var col: int = floori(float(n - 1) / 3.0)
		var row: int = (n - 1) % 3
		var p: Vector3 = Vector3(
			-0.1 + float(col) * 0.2, TOP_H + 0.045, TOP_Z - 0.4 + float(row) * 0.2
		)
		_box(p, Vector3(0.17, 0.008, 0.17), RED if reds.has(n) else BLACK)
	_box(
		Vector3(-0.3, TOP_H + 0.045, TOP_Z + 0.35), Vector3(0.17, 0.008, 0.5), Color(0.1, 0.45, 0.2)
	)
	# Chips.
	for i: int in 6:
		_cyl(
			Vector3(1.1, TOP_H + 0.05 + float(i) * 0.02, TOP_Z - 0.5),
			0.05,
			0.018,
			GOLD if i % 2 == 0 else RED
		)


func _blackjack() -> void:
	# Sieben Wettkreise im Bogen, Kartenschuh und Chipschale beim Croupier.
	for i: int in 7:
		var a: float = lerpf(-1.0, 1.0, float(i) / 6.0)
		var p: Vector3 = Vector3(a * 1.2, TOP_H + 0.045, TOP_Z - 0.38 + absf(a) * absf(a) * 0.35)
		_cyl(p, 0.13, 0.008, Color(0.9, 0.85, 0.6))
		_cyl(p + Vector3(0.0, 0.002, 0.0), 0.105, 0.01, FELT)
	_box(Vector3(1.1, TOP_H + 0.1, TOP_Z + 0.55), Vector3(0.22, 0.14, 0.3), BLACK)
	_box(Vector3(-0.2, TOP_H + 0.045, TOP_Z + 0.5), Vector3(1.0, 0.01, 0.2), Color(0.08, 0.2, 0.12))
	for i: int in 5:
		_cyl(
			Vector3(-0.9, TOP_H + 0.05 + float(i) * 0.02, TOP_Z + 0.5),
			0.05,
			0.018,
			RED if i % 2 == 0 else BLACK
		)
	# Kaffeebecher des Croupiers.
	_cyl(Vector3(0.7, TOP_H + 0.1, TOP_Z + 0.6), 0.05, 0.12, Color(0.95, 0.95, 0.95))


func _box(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _add(mesh, pos, color)


func _cyl(pos: Vector3, radius: float, height: float, color: Color) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	return _add(mesh, pos, color)


func _add(mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	mi.material_override = mat
	add_child(mi)
	return mi
