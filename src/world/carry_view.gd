class_name CarryView
extends Node3D
## Was der Spieler trägt (M5.7 Holzwirtschaft Teil 2, [HandLogs]): in der Ego-Sicht die Trage
## (`assets/models/yard/back_carrier.glb`, drei Plätze, mit Tragegurt zwei Lagen) über der
## linken Schulter mit den Stämmen, ab dem Handkarren (`hand_cart.glb`, Animation „roll“) der
## Karren vor dem Spieler mit bis zu 15 Stämmen. Sichtbar nur mit Stämmen und zu Fuß.
##
## Der Knoten hängt am Körper des [PlayerRig] (Füße, dreht mit dem Kurs); die Trage hängt an der
## Kamera ([method build]).

const CARRIER_MODEL: String = "res://assets/models/yard/back_carrier.glb"
const CART_MODEL: String = "res://assets/models/yard/hand_cart.glb"
## Lage der Trage an der Kamera: über der linken Schulter, Stämme zeigen nach vorn.
const SHOULDER_POS: Vector3 = Vector3(-0.93, -0.12, -0.89)
const SHOULDER_ROT_DEG: Vector3 = Vector3(0.0, 70.0, 6.0)
## Stämme auf der Trage: Größe, Abstand der zweiten Lage (Tragegurt).
const CARRIER_LOG_SCALE: float = 0.45
const CARRIER_LAYER: float = 0.2
## Karren: Abstand vor den Füßen (m), Stämme je Lage, Lagen-Abstand, Größe.
const CART_AHEAD: float = 2.3
const CART_PER_LAYER: int = 4
const CART_LOG_SCALE: float = 0.42
const CART_LAYER: float = 0.2
## Ab dieser Geschwindigkeit (m/s) rollt der Karren.
const ROLL_SPEED: float = 0.4

## Zahl der Stämme und Trage-Stufe (0 Trage, 1 Tragegurt, 2 Handkarren).
var carried: int = 0
var stage: int = 0

var _shoulder: Node3D = null
var _carrier: Node3D = null
var _cart: Node3D = null
var _carrier_logs: Array[MeshInstance3D] = []
var _cart_logs: Array[MeshInstance3D] = []


## Baut Trage (an [param camera]) und Karren (an diesem Knoten).
func build(camera: Camera3D) -> void:
	name = "Carry"
	_shoulder = Node3D.new()
	_shoulder.name = "CarryShoulder"
	_shoulder.position = SHOULDER_POS
	_shoulder.rotation_degrees = SHOULDER_ROT_DEG
	camera.add_child(_shoulder)
	if ResourceLoader.exists(CARRIER_MODEL):
		_carrier = (load(CARRIER_MODEL) as PackedScene).instantiate() as Node3D
		_carrier.name = "BackCarrier"
		AssetMeshes.toonify(_carrier)
		_shoulder.add_child(_carrier)
		for k: int in 6:
			var slot: Node3D = _carrier.find_child("log_%d" % (k % 3 + 1), true, false) as Node3D
			var mi: MeshInstance3D = _log_instance(CARRIER_LOG_SCALE)
			# Stämme quer zur Trage (längs lokal X), zweite Lage nach hinten versetzt.
			mi.rotation.y = PI * 0.5
			var at: Vector3 = slot.position if slot != null else Vector3(0.0, -0.4 + 0.2 * k, 0.4)
			mi.position = at + Vector3(0.0, -0.08, CARRIER_LAYER * floorf(k / 3.0))
			_carrier.add_child(mi)
			_carrier_logs.append(mi)
	if ResourceLoader.exists(CART_MODEL):
		_cart = (load(CART_MODEL) as PackedScene).instantiate() as Node3D
		_cart.name = "HandCart"
		# Paket Q (N1): Räder neben den Kasten, Griffstange weg.
		CartModel.fix(_cart)
		AssetMeshes.toonify(_cart)
		# Griff (Modell −Z) zum Spieler.
		_cart.rotation.y = PI
		_cart.position = Vector3(0.0, 0.0, -CART_AHEAD)
		add_child(_cart)
		var load_node: Node3D = _cart.find_child("load", true, false) as Node3D
		var base: Vector3 = load_node.position if load_node != null else Vector3(0.0, 0.65, 0.0)
		for k: int in 15:
			var layer: int = floori(k / float(CART_PER_LAYER))
			var col: int = k % CART_PER_LAYER
			var mi: MeshInstance3D = _log_instance(CART_LOG_SCALE)
			var x: float = (float(col) - (CART_PER_LAYER - 1) * 0.5) * 0.22
			mi.position = (
				base + Vector3(x + (0.11 if layer % 2 == 1 else 0.0), layer * CART_LAYER, 0.0)
			)
			mi.position.y -= 0.12
			_cart.add_child(mi)
			_cart_logs.append(mi)
	set_load(0, 0)


func _log_instance(s: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = HandLogView.log_mesh()
	mi.scale = Vector3.ONE * s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## [param n] Stämme auf der Trage bei Trage-Stufe [param p_stage]; [param on_foot] = false
## blendet alles aus (im Fahrzeug).
func set_load(n: int, p_stage: int, on_foot: bool = true) -> void:
	carried = n
	stage = p_stage
	var cart_on: bool = on_foot and n > 0 and p_stage >= 2 and _cart != null
	var carrier_on: bool = on_foot and n > 0 and not cart_on
	if _shoulder != null:
		_shoulder.visible = carrier_on
	for k: int in _carrier_logs.size():
		_carrier_logs[k].visible = k < n
	if _cart != null:
		_cart.visible = cart_on
	for k: int in _cart_logs.size():
		_cart_logs[k].visible = k < n


## Globale Lage des Platzes [param k] (0 = unterster Stamm) auf der Trage bzw. im Karren bei
## Trage-Stufe [param p_stage] (Start bzw. Ziel der fliegenden Stämme, Playtest-Runde 2); ohne
## Modell ein Punkt links vor der Kamera.
func slot_global(k: int, p_stage: int) -> Vector3:
	var list: Array[MeshInstance3D] = (
		_cart_logs if p_stage >= 2 and _cart != null else _carrier_logs
	)
	if list.is_empty():
		var cam: Node3D = _shoulder.get_parent() as Node3D if _shoulder != null else self
		return cam.global_transform * Vector3(-0.5, -0.4, -0.8)
	return list[clampi(k, 0, list.size() - 1)].global_position


## true, wenn die Trage bzw. der Karren zu sehen ist (Tests).
func carrier_shown() -> bool:
	return _shoulder != null and _shoulder.visible


func cart_shown() -> bool:
	return _cart != null and _cart.visible


## Karren rollt beim Gehen ([param speed] m/s).
func animate(speed: float) -> void:
	if _cart == null or not _cart.visible:
		return
	var ap: AnimationPlayer = VehicleModels.player_of(_cart)
	if ap == null:
		return
	var anim: String = "roll" if speed > ROLL_SPEED else "idle"
	if ap.has_animation(anim) and ap.current_animation != anim:
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		ap.play(anim)
