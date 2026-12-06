class_name CasinoStation
extends Node3D
## Das Kasino der Basis (Raum `casino`): sobald der Raum freigeschaltet ist, liegt ein Teppich im
## Raum, gedämpftes Licht hängt über zwei Tischen (Roulette, Blackjack, [CasinoTable]) mit je einem
## Croupier ([CasinoDealer]) und ein Leuchtschild hängt an der Rückwand. Davor, solange der Raum
## zu ist, reagiert die Tür auf den Blick (E schaltet frei). Die Tischflächen sind feste Teile
## ([DefsBase.FixedDef]) und als Hindernis in [member BaseWorld.walls] eingetragen
## ([constant BaseWorld.SOLID_FIXED]). Der Knoten baut sich nach dem Spielstand auf und ab
## ([method refresh]); alles Spielerische läuft über [CasinoOverlay] und Befehle.

const CARPET: Color = Color(0.36, 0.05, 0.09)
const CARPET_EDGE: Color = Color(0.72, 0.55, 0.2)
const LAMP_COLOR: Color = Color(1.0, 0.72, 0.42)
const LAMP_ENERGY: float = 2.2
const SPOT_ENERGY: float = 6.0
const CHECK_INTERVAL: float = 0.25
## Querschnitt der Tür für die Blickprüfung (m): Höhe und Tiefe.
const DOOR_H: float = 3.0
const DOOR_PAD: float = 0.4

var def: DefsBase.BaseDef = null
var tables: Dictionary[String, CasinoTable] = {}
## true, solange der Raum aufgebaut ist.
var built: bool = false

var _door_box: AABB = AABB()
var _acc: float = 0.0
var _content: Node3D = null


func setup(p_def: DefsBase.BaseDef) -> void:
	name = "CasinoStation"
	def = p_def
	var d: Rect2 = CasinoLayout.door_rect(def)
	if d.has_area():
		_door_box = AABB(
			Vector3(d.position.x - DOOR_PAD, 0.0, d.position.y - DOOR_PAD),
			Vector3(d.size.x + 2.0 * DOOR_PAD, DOOR_H, d.size.y + 2.0 * DOOR_PAD)
		)
	refresh()


func _process(delta: float) -> void:
	_acc += delta
	if _acc >= CHECK_INTERVAL:
		_acc = 0.0
		refresh()


## Raum mit dem Spielstand abgleichen: aufbauen, sobald er offen ist.
## Der Croupier am Tisch [param table] spielt die Action [param action] ([CasinoDealer]).
func react(table: String, action: String) -> void:
	if tables.has(table) and tables[table].dealer != null:
		tables[table].dealer.play(action)


func refresh() -> void:
	if def == null or not def.casino.enabled or not GameManager.is_running():
		return
	var open: bool = GameManager.session.state.base.rooms.has(def.casino.room)
	if open and not built:
		_build()
	elif not open and built:
		_clear()


## Kandidaten auf dem Blickstrahl: die Tische (offen) bzw. die Tür (zu).
func targets(from: Vector3, dir: Vector3, reach: float) -> Array[Interaction.Target]:
	var out: Array[Interaction.Target] = []
	if not built:
		if _door_box.has_volume():
			var hit: Variant = _door_box.intersects_ray(from, dir)
			if hit != null:
				var t: float = (hit as Vector3).distance_to(from)
				if t <= reach:
					var c: Interaction.Target = Interaction.Target.of(
						Interaction.Kind.BASE_STATION, t
					)
					c.id = CasinoLayout.DOOR
					c.name_key = "CASINO_DOOR_NAME"
					out.append(c)
		return out
	for id: String in tables:
		var t2: float = tables[id].ray_hit(from, dir, reach)
		if t2 >= 0.0:
			var c2: Interaction.Target = Interaction.Target.of(Interaction.Kind.BASE_STATION, t2)
			c2.id = id
			c2.name_key = (
				"CASINO_TABLE_ROULETTE" if id == CasinoLayout.ROULETTE else "CASINO_TABLE_BLACKJACK"
			)
			out.append(c2)
	return out


func _build() -> void:
	built = true
	_content = Node3D.new()
	_content.name = "CasinoRoom"
	add_child(_content)
	var room: Rect2 = CasinoLayout.room_rect(def)
	_carpet(room)
	_lamps(room)
	_sign(room)
	for id: String in CasinoLayout.TABLES:
		var r: Rect2 = CasinoLayout.table_rect(def, id)
		if not r.has_area():
			continue
		var tb: CasinoTable = CasinoTable.new()
		_content.add_child(tb)
		# Front (−Z) zeigt nach −x, zur Tür; der Croupier steht an der Rückwand.
		tb.build(id, r.get_center(), PI * 0.5)
		tables[id] = tb
		_spot(tb)


func _clear() -> void:
	built = false
	tables.clear()
	if _content != null:
		remove_child(_content)
		_content.queue_free()
		_content = null


func _carpet(room: Rect2) -> void:
	var inset: float = 0.6
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(room.size.x - 2.0 * inset, 0.03, room.size.y - 2.0 * inset)
	_mesh(mesh, Vector3(room.get_center().x, 0.016, room.get_center().y), CARPET, 1.0)
	var edge: BoxMesh = BoxMesh.new()
	edge.size = Vector3(room.size.x - 2.0 * inset + 0.3, 0.02, room.size.y - 2.0 * inset + 0.3)
	_mesh(edge, Vector3(room.get_center().x, 0.008, room.get_center().y), CARPET_EDGE, 0.6)


## Gedämpfte Hängelampen im Raster über dem Raum.
func _lamps(room: Rect2) -> void:
	var h: float = float(def.room(def.casino.room).height_cm) * 0.01
	for i: int in 3:
		for j: int in 2:
			var p: Vector3 = Vector3(
				room.position.x + room.size.x * (0.2 + 0.3 * float(i)),
				h - 0.9,
				room.position.y + room.size.y * (0.3 + 0.4 * float(j))
			)
			var shade: CylinderMesh = CylinderMesh.new()
			shade.top_radius = 0.1
			shade.bottom_radius = 0.38
			shade.height = 0.3
			var m: MeshInstance3D = _mesh(shade, p, Color(0.15, 0.08, 0.05), 0.6)
			var glow: StandardMaterial3D = StandardMaterial3D.new()
			glow.albedo_color = LAMP_COLOR
			glow.emission_enabled = true
			glow.emission = LAMP_COLOR
			glow.emission_energy_multiplier = 1.6
			var bulb: SphereMesh = SphereMesh.new()
			bulb.radius = 0.14
			bulb.height = 0.28
			var b: MeshInstance3D = MeshInstance3D.new()
			b.mesh = bulb
			b.material_override = glow
			b.position = Vector3(0.0, -0.1, 0.0)
			m.add_child(b)
			var l: OmniLight3D = OmniLight3D.new()
			l.light_color = LAMP_COLOR
			l.light_energy = LAMP_ENERGY
			l.omni_range = 9.0
			l.position = Vector3(0.0, -0.4, 0.0)
			m.add_child(l)


## Scheinwerfer von oben auf die Tischplatte.
func _spot(tb: CasinoTable) -> void:
	var s: SpotLight3D = SpotLight3D.new()
	s.light_color = Color(1.0, 0.9, 0.75)
	s.light_energy = SPOT_ENERGY
	s.spot_range = 7.0
	s.spot_angle = 38.0
	s.position = Vector3(0.0, 4.2, CasinoTable.TOP_Z)
	s.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	tb.add_child(s)


## Leuchtschild an der Rückwand (Ostwand), lesbar von der Tür aus.
func _sign(room: Rect2) -> void:
	var h: float = float(def.room(def.casino.room).height_cm) * 0.01
	var l: Label3D = Label3D.new()
	l.text = tr("CASINO_SIGN")
	l.font_size = 96
	l.pixel_size = 0.0075
	l.modulate = Color(1.0, 0.8, 0.35)
	l.outline_modulate = Color(0.3, 0.05, 0.05)
	l.outline_size = 14
	l.shaded = false
	l.double_sided = false
	l.position = Vector3(room.end.x - 0.45, h - 1.4, room.get_center().y)
	l.rotation.y = -PI * 0.5
	_content.add_child(l)


func _mesh(mesh: Mesh, pos: Vector3, color: Color, rough: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mi.material_override = mat
	_content.add_child(mi)
	return mi
