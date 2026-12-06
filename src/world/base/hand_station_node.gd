class_name HandStationNode
extends Node3D
## Ansicht einer Hand-Station in der Basis (Paket B10): das Modell aus `assets/models/base/hand/`
## (alle elf Stationen) oder, bis das Asset da ist, ein
## beschrifteter Quader als Platzhalter. Beim Arbeiten gibt es einen Ruck am beweglichen Teil,
## Funken bei Perfekt-Treffern und Späne sonst. Nach dem Umrüsten ([method set_automated]) steht
## statt des Handwerkzeugs eine Maschine mit Motor und grüner Statuslampe da. Die Blickprüfung
## ([method ray_hit]) und der Grundriss als Hindernis ([method add_collider]) kommen aus
## [BaseModels].

## Bewegliche Teile der Modelle (Namen der Pivots), das erste vorhandene ruckelt.
const PIVOTS: PackedStringArray = [
	"saw",
	"crank",
	"hammer",
	"stamp",
	"shovel",
	"flap",
	"knife",
	"stirrer",
	"spray",
	"press",
	"sieve"
]
## Höhe der Platzhalter (m) und Farbe der Handwerkzeuge, der Maschinen und der Statuslampe.
const PLACEHOLDER_H: float = 1.1
const COLOR_HAND: Color = Color(0.62, 0.46, 0.28)
const COLOR_MACHINE: Color = Color(0.36, 0.4, 0.46)
const COLOR_LAMP_OFF: Color = Color(0.5, 0.15, 0.1)
const COLOR_LAMP_ON: Color = Color(0.2, 1.0, 0.35)
const KICK_S: float = 0.22
## Länge der Umrüst-Verwandlung (s): Handwerkzeug schrumpft, Maschine wächst, Lampe springt.
const MORPH_S: float = 0.7

var id: String = ""
var automated: bool = false
## Hüllquader im Koordinatensystem der Station.
var box: AABB = AABB()
## Das Modell (null beim Platzhalter) und die Maschine nach dem Umrüsten.
var model: Node3D = null
var machine: Node3D = null

var _hand: Node3D = null
var _pivot: Node3D = null
var _pivot_rest: Vector3 = Vector3.ZERO
var _lamp: MeshInstance3D = null
var _sparks: CPUParticles3D = null
var _kick_t: float = 99.0
var _morph_t: float = 99.0
var _label: Label3D = null


## Baut die Station [param sd] mit Mitte [param at] (Basis-Koordinaten) und Drehung [param yaw]; die
## Grundfläche des Platzhalters ist [param footprint] (m).
func build(sd: DefsHandStations.StationDef, at: Vector2, yaw: float, footprint: Vector2) -> void:
	id = sd.id
	name = "Hand_" + sd.id
	position = Vector3(at.x, 0.0, at.y)
	rotation.y = yaw
	_hand = Node3D.new()
	_hand.name = "Hand"
	add_child(_hand)
	var path: String = sd.model.trim_prefix("base/")
	model = BaseModels.instance(path) if path != "" else null
	if model != null:
		_hand.add_child(model)
		box = BaseModels.bounds(model)
		for part: String in PIVOTS:
			_pivot = BaseModels.find_part(model, part)
			if _pivot != null:
				_pivot_rest = _pivot.position
				break
	else:
		box = AABB(
			Vector3(-footprint.x * 0.5, 0.0, -footprint.y * 0.5),
			Vector3(footprint.x, PLACEHOLDER_H, footprint.y)
		)
		_hand.add_child(_block(box, COLOR_HAND, "Placeholder"))
	_sparks = _make_sparks()
	_sparks.position = Vector3(0.0, box.end.y * 0.8, 0.0)
	add_child(_sparks)
	_label = Label3D.new()
	_label.name = "Name"
	_label.text = tr(sd.name_key)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 48
	_label.pixel_size = 0.006
	_label.outline_size = 12
	_label.no_depth_test = false
	_label.position = Vector3(0.0, box.end.y + 0.45, 0.0)
	_label.visible = model == null
	add_child(_label)


## Quader für Platzhalter und Maschine.
func _block(b: AABB, color: Color, node_name: String) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = b.size
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = m
	mi.position = b.get_center()
	return mi


func _make_sparks() -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Sparks"
	p.emitting = false
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0.0, -7.0, 0.0)
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.035
	mesh.height = 0.07
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.86, 0.25)
	mesh.material = m
	p.mesh = mesh
	return p


## Maschine (nach dem Umrüsten): Gehäuse, Motor und Statuslampe, gleiche Grundfläche.
func _build_machine() -> void:
	machine = Node3D.new()
	machine.name = "Machine"
	var shrink: Vector3 = Vector3(0.8, 0.9, 0.8)
	var size: Vector3 = box.size * shrink
	var mid: Vector3 = box.get_center() * Vector3(1.0, 0.0, 1.0)
	var body: AABB = AABB(mid - Vector3(size.x, 0.0, size.z) * 0.5, size)
	machine.add_child(_block(body, COLOR_MACHINE, "Housing"))
	var motor: MeshInstance3D = MeshInstance3D.new()
	motor.name = "Motor"
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.22
	cyl.height = 0.5
	var mm: StandardMaterial3D = StandardMaterial3D.new()
	mm.albedo_color = Color(0.2, 0.22, 0.26)
	cyl.material = mm
	motor.mesh = cyl
	motor.rotation.z = PI * 0.5
	motor.position = Vector3(body.end.x + 0.2, body.size.y * 0.5, body.get_center().z)
	machine.add_child(motor)
	_lamp = MeshInstance3D.new()
	_lamp.name = "StatusLamp"
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 0.1
	sph.height = 0.2
	var lm: StandardMaterial3D = StandardMaterial3D.new()
	lm.albedo_color = COLOR_LAMP_OFF
	lm.emission_enabled = true
	lm.emission = COLOR_LAMP_OFF
	sph.material = lm
	_lamp.mesh = sph
	_lamp.position = Vector3(body.get_center().x, body.end.y + 0.14, body.position.z + 0.2)
	machine.add_child(_lamp)
	machine.visible = false
	add_child(machine)


## true: Maschine statt Handwerkzeug. [param animate] spielt die Verwandlung ab (Umrüst-Moment),
## sonst springt die Ansicht (Spielstand laden).
func set_automated(on: bool, animate: bool = false) -> void:
	if on == automated and machine != null:
		return
	automated = on
	if on and machine == null:
		_build_machine()
	if machine == null:
		return
	if not on:
		machine.visible = false
		_hand.visible = true
		return
	machine.visible = true
	_set_lamp(true)
	if animate:
		_morph_t = 0.0
		_set_lamp(false)
	else:
		_morph_t = 99.0
		_hand.visible = false
		machine.scale = Vector3.ONE


func _set_lamp(on: bool) -> void:
	if _lamp == null:
		return
	var m: StandardMaterial3D = (_lamp.mesh as SphereMesh).material as StandardMaterial3D
	var c: Color = COLOR_LAMP_ON if on else COLOR_LAMP_OFF
	m.albedo_color = c
	m.emission = c
	m.emission_energy_multiplier = 2.0 if on else 0.6


## Ein Arbeitsgang: Ruck am beweglichen Teil, Funken ([param perfect]) oder Späne.
func work_pulse(perfect: bool) -> void:
	_kick_t = 0.0
	if _sparks == null:
		return
	var m: StandardMaterial3D = (_sparks.mesh as SphereMesh).material as StandardMaterial3D
	m.albedo_color = Color(1.0, 0.86, 0.25) if perfect else Color(0.85, 0.7, 0.5)
	_sparks.amount = 22 if perfect else 8
	_sparks.restart()
	_sparks.emitting = true


## Verwandlung sofort beenden (nächstes Bild zeigt die fertige Maschine; Screenshots).
func skip_morph() -> void:
	if _morph_t < MORPH_S:
		_morph_t = MORPH_S - 0.0001


## Fortschritt der Verwandlung 0 … 1 (1 = fertig oder keine).
func morph_progress() -> float:
	return clampf(_morph_t / MORPH_S, 0.0, 1.0)


func _process(delta: float) -> void:
	if _kick_t < KICK_S:
		_kick_t += delta
		var k: float = sin(clampf(_kick_t / KICK_S, 0.0, 1.0) * PI)
		if _pivot != null:
			_pivot.position = _pivot_rest + Vector3(0.0, 0.07 * k, 0.0)
		_hand.scale = Vector3(1.0, 1.0 - 0.03 * k, 1.0)
	elif _hand != null and not automated:
		_hand.scale = Vector3.ONE
	if _morph_t < MORPH_S:
		_morph_t += delta
		var t: float = clampf(_morph_t / MORPH_S, 0.0, 1.0)
		_hand.visible = t < 0.5
		_hand.scale = Vector3.ONE * (1.0 - t * 2.0) if t < 0.5 else Vector3.ONE
		machine.scale = Vector3.ONE * (0.2 + 0.8 * clampf((t - 0.3) / 0.7, 0.0, 1.0))
		if t >= 1.0:
			machine.scale = Vector3.ONE
			_set_lamp(true)
			_hand.visible = false
	if automated and _lamp != null and _morph_t >= MORPH_S:
		var m: StandardMaterial3D = (_lamp.mesh as SphereMesh).material as StandardMaterial3D
		m.emission_energy_multiplier = 1.6 + 0.5 * sin(Time.get_ticks_msec() * 0.006)


## Abstand (m) auf dem Blickstrahl, an dem er die Station trifft; −1 ohne Treffer.
func ray_hit(from: Vector3, dir: Vector3, max_t: float) -> float:
	return BaseModels.ray_box(self, box, from, dir, max_t)


## Grundriss als Hindernis in [param walls] eintragen.
func add_collider(walls: PackedFloat32Array) -> void:
	BaseModels.add_collider(walls, self, box, 0.05)
