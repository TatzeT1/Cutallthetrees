class_name TeleporterStation
extends Node3D
## Teleporter-Station der Basis (Paket B9): Modell `teleporter_s1`/`teleporter_s4` mit Tor und
## Ring, dazu der leuchtende Bodenring des Felds. Das Tor „fährt hoch“, sobald
## ein Reiseziel gewählt ist (Kartentisch) und der Spieler im Feld steht: [method set_charge]
## (0..1) lässt den Ring kreisen und heller leuchten. Fehlt das Modell, steht eine Graubox-Platte
## da. Die Auslöse-Logik (Feld betreten, Wartezeit) bleibt in [BaseWorld].

const COLOR_PAD: Color = Color(0.35, 0.9, 1.0)
## Ring: Drehung (rad/s) im Leerlauf und bei voller Ladung.
const SPIN_IDLE: float = 0.35
const SPIN_FULL: float = 3.2

var model: Node3D = null
## Hüllquader des Modells (Koordinaten der Station).
var box: AABB = AABB()

var _ring: Node3D = null
var _glow: MeshInstance3D = null
var _light: OmniLight3D = null
var _charge: float = 0.0
var _clock: float = 0.0


## Baut die Station an Basis-Koordinate [param at] (x, z) mit Feldradius [param radius].
func build(at: Vector2, radius: float, look: String, yaw: float) -> void:
	name = "TeleporterStation"
	position = Vector3(at.x, 0.0, at.y)
	rotation.y = yaw
	model = BaseModels.instance("teleporter_" + look)
	if model != null:
		add_child(model)
		box = BaseModels.bounds(model)
		_ring = BaseModels.find_part(model, "ring")
	else:
		_build_fallback(radius)
	_build_glow(radius)
	_build_light()


## Ladung des Tors (0 = ruht, 1 = voll hochgefahren).
func set_charge(k: float) -> void:
	_charge = clampf(k, 0.0, 1.0)


func charge() -> float:
	return _charge


## Abstand (m) auf dem Blickstrahl, an dem er das Modell trifft; −1 ohne Treffer.
func ray_hit(from: Vector3, dir: Vector3, max_t: float) -> float:
	return BaseModels.ray_box(self, box, from, dir, max_t)


func _process(delta: float) -> void:
	_clock += delta
	var spin: float = lerpf(SPIN_IDLE, SPIN_FULL, _charge)
	if _ring != null:
		_ring.rotate_object_local(Vector3.FORWARD, spin * delta)
	if _glow != null:
		var s: float = 1.0 + 0.06 * sin(_clock * 3.0) + _charge * 0.4
		_glow.scale = Vector3(s, 1.0, s)
	if _light != null:
		_light.light_energy = 1.6 + 2.4 * _charge


func _build_fallback(radius: float) -> void:
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.08
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "PadDisc"
	node.mesh = disc
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.16, 0.2)
	node.material_override = m
	node.position = Vector3(0.0, 0.04, 0.0)
	add_child(node)
	box = AABB(Vector3(-radius, 0.0, -radius), Vector3(radius * 2.0, 0.1, radius * 2.0))


func _build_glow(radius: float) -> void:
	var glow: StandardMaterial3D = StandardMaterial3D.new()
	glow.albedo_color = COLOR_PAD
	glow.emission_enabled = true
	glow.emission = COLOR_PAD
	glow.emission_energy_multiplier = 1.6
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = radius - 0.14
	ring.outer_radius = radius
	ring.material = glow
	_glow = MeshInstance3D.new()
	_glow.name = "PadRing"
	_glow.mesh = ring
	_glow.position = Vector3(0.0, 0.12, 0.0)
	add_child(_glow)


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.name = "PadLight"
	_light.light_color = COLOR_PAD
	_light.light_energy = 1.6
	_light.omni_range = 9.0
	_light.position = Vector3(0.0, 1.4, 0.0)
	add_child(_light)
