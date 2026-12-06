class_name BaseChuteView
extends Node3D
## Röhre und Schacht in der Basis (Paket B8, `docs/PLAN_BASIS.md` 4.3): ein durchsichtiges Rohr
## von der Decke zum Schacht (das feste Teil `chute`, Modell aus dem Werk) und die Fall-Animation:
## Meldet der Kern Lose aus der Röhre ([signal GameManager.tube_dropped]), fallen Stämme aus einer
## kleinen Warteschlange durch das Rohr in den Schacht. Bei vielen Losen bündelt die Darstellung
## (höchstens [constant MAX_LOGS] Stämme gleichzeitig, jedes steht für mehrere Lose).

## Höchstzahl Stämme im Fall, Abstand zwischen zwei Stämmen (s) und Fallbeschleunigung (m/s²).
const MAX_LOGS: int = 12
const SPAWN_GAP_S: float = 0.14
const GRAVITY: float = 14.0
## Höhe, auf der die Stämme im Schacht verschwinden (m), und Rohrradius (m).
const MOUTH_Y: float = 3.2
const TUBE_RADIUS: float = 0.55
const LOG_LEN: float = 1.3
const LOG_RADIUS: float = 0.13

## Stämme, die am Schacht liegen (Halde, höchstens [constant PILE_MAX] sichtbar), Abstand der Halde
## von der Rohrmitte in x (m).
const PILE_MAX: int = 12
const PILE_X: float = 2.3

## Stämme am Schacht (Röhre und Schacht-Teil, [ChuteTake.stock]); gesetzt von [method set_stock].
var stock: int = -1
## Stämme, die noch zu zeigen sind (Warteschlange der Darstellung).
var pending: int = 0
## Zahl der Stämme im Fall (Tests).
var falling: int = 0

var _top_y: float = 8.0
var _center: Vector3 = Vector3.ZERO
var _spawn_t: float = 0.0
var _logs: Array[Dictionary] = []
var _pile: Node3D = null
var _log_mesh: CylinderMesh = null
var _log_mat: StandardMaterial3D = null
var _gear: Node3D = null
var _gear_level: int = -1


## Baut das Rohr über der Mitte [param center] (Boden) bis zur Deckenhöhe [param ceiling_m].
func setup(center: Vector3, ceiling_m: float) -> void:
	name = "ChuteView"
	_center = center
	_top_y = ceiling_m
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.85, 0.95, 0.16)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.2
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = TUBE_RADIUS
	tube.bottom_radius = TUBE_RADIUS
	tube.height = ceiling_m - MOUTH_Y
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 16
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Tube"
	node.mesh = tube
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(center.x, MOUTH_Y + tube.height * 0.5, center.z)
	add_child(node)
	_log_mesh = CylinderMesh.new()
	_log_mesh.top_radius = LOG_RADIUS
	_log_mesh.bottom_radius = LOG_RADIUS
	_log_mesh.height = LOG_LEN
	_log_mesh.radial_segments = 8
	_log_mat = StandardMaterial3D.new()
	_log_mat.albedo_color = Color(0.45, 0.3, 0.17)
	_log_mat.roughness = 0.95
	if not GameManager.tube_dropped.is_connected(_on_drop):
		GameManager.tube_dropped.connect(_on_drop)


## Zeigt die Ausbaustufe „Röhren-Durchsatz“ ([param level], 0 = nichts): je Stufe ein Stahlring um
## das Rohr, ab Stufe 3 zusätzlich Pumpenkästen an den Seiten, bei Stufe 5 ein Leuchtring oben.
## Baut nur neu, wenn sich die Stufe ändert.
func set_level(level: int) -> void:
	if level == _gear_level or _log_mesh == null:
		return
	_gear_level = level
	if _gear != null:
		remove_child(_gear)
		_gear.queue_free()
	_gear = Node3D.new()
	_gear.name = "TubeGear"
	add_child(_gear)
	var steel: StandardMaterial3D = StandardMaterial3D.new()
	steel.albedo_color = Color(0.42, 0.45, 0.5)
	steel.metallic = 0.6
	steel.roughness = 0.45
	var span: float = _top_y - MOUTH_Y
	for k: int in mini(level, 5):
		var ring: CylinderMesh = CylinderMesh.new()
		ring.top_radius = TUBE_RADIUS + 0.07
		ring.bottom_radius = TUBE_RADIUS + 0.07
		ring.height = 0.16
		ring.radial_segments = 16
		var y: float = MOUTH_Y + span * (0.12 + 0.15 * float(k))
		_gear_part(ring, steel, Vector3(_center.x, y, _center.z))
	if level >= 3:
		var motor: BoxMesh = BoxMesh.new()
		motor.size = Vector3(0.5, 0.7, 0.5)
		var pumps: int = level - 2
		for k: int in pumps:
			var side: float = 1.0 if k % 2 == 0 else -1.0
			var at: Vector3 = Vector3(
				_center.x + side * (TUBE_RADIUS + 0.35),
				MOUTH_Y + span * (0.3 + 0.12 * float(k)),
				_center.z
			)
			_gear_part(motor, steel, at)
	if level >= 5:
		var glow: StandardMaterial3D = StandardMaterial3D.new()
		glow.albedo_color = Color(0.5, 0.95, 0.6)
		glow.emission_enabled = true
		glow.emission = Color(0.3, 0.9, 0.45)
		glow.emission_energy_multiplier = 1.6
		var halo: CylinderMesh = CylinderMesh.new()
		halo.top_radius = TUBE_RADIUS + 0.1
		halo.bottom_radius = TUBE_RADIUS + 0.1
		halo.height = 0.07
		halo.radial_segments = 16
		_gear_part(halo, glow, Vector3(_center.x, _top_y - 0.25, _center.z))


func _gear_part(mesh: Mesh, mat: Material, at: Vector3) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gear.add_child(m)


func _exit_tree() -> void:
	if GameManager.tube_dropped.is_connected(_on_drop):
		GameManager.tube_dropped.disconnect(_on_drop)


## Lose melden ([param lots]); die Darstellung zeigt höchstens [constant MAX_LOGS] Stämme auf
## einmal (ein Stamm steht bei hohem Durchsatz für mehrere Lose).
func drop(lots: int) -> void:
	pending = mini(pending + lots, MAX_LOGS * 4)


## Zeigt [param n] Stämme als Halde neben dem Schacht (Spieler nimmt sie mit E). Ändert sich der
## Vorrat nicht, passiert nichts.
func set_stock(n: int) -> void:
	if n == stock or _log_mesh == null:
		return
	if stock < 0 and n > 0:
		# Heimkehr mit Vorrat: die Stämme rutschen noch einmal sichtbar durchs Rohr.
		drop(mini(n, 4))
	stock = n
	if _pile != null:
		_pile.queue_free()
	_pile = Node3D.new()
	_pile.name = "Pile"
	add_child(_pile)
	for i: int in mini(n, PILE_MAX):
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = _log_mesh
		node.material_override = _log_mat
		var row: int = i >> 2
		var col: int = i & 3
		node.rotation = Vector3(0.0, 0.2 * float(col) - 0.3, PI * 0.5)
		node.position = Vector3(
			_center.x + PILE_X + 0.15 * float(row % 2),
			LOG_RADIUS + 2.05 * LOG_RADIUS * float(row),
			_center.z + (float(col) - 1.5) * 2.05 * LOG_RADIUS
		)
		_pile.add_child(node)


func _on_drop(lots: int) -> void:
	drop(lots)


func _process(delta: float) -> void:
	_spawn_t -= delta
	if pending > 0 and _spawn_t <= 0.0 and _logs.size() < MAX_LOGS:
		_spawn_t = SPAWN_GAP_S
		pending -= 1
		_spawn()
	var keep: Array[Dictionary] = []
	for l: Dictionary in _logs:
		var node: MeshInstance3D = l["node"]
		var v: float = (l["v"] as float) + GRAVITY * delta
		var y: float = node.position.y - v * delta
		l["v"] = v
		if y <= MOUTH_Y:
			node.queue_free()
		else:
			node.position.y = y
			node.rotate_y(delta * (l["spin"] as float))
			keep.append(l)
	_logs = keep
	falling = _logs.size()


func _spawn() -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = _log_mesh
	node.material_override = _log_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var k: int = _logs.size()
	var jitter: Vector3 = Vector3(sin(float(k) * 2.4), 0.0, cos(float(k) * 1.7)) * 0.18
	node.position = Vector3(_center.x, _top_y - 0.3, _center.z) + jitter
	node.rotation = Vector3(0.3 * sin(float(k)), 0.0, 0.25 * cos(float(k) * 1.3))
	add_child(node)
	_logs.append({"node": node, "v": 0.0, "spin": 1.5 + float(k % 3)})
