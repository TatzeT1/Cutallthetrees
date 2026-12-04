class_name CarryView
extends Node3D
## Was der Spieler trägt (M5.7 Holzwirtschaft Teil 2, [HandLogs]): in der Ego-Sicht die Trage
## (`assets/models/yard/back_carrier.glb`, drei Plätze, mit Tragegurt zwei Lagen) über der
## linken Schulter mit den Stämmen, ab dem Handkarren (`hand_cart.glb`, Animation „roll“) der
## Karren mit bis zu 15 Stämmen, den der Spieler HINTER sich herzieht (Deichsel zu ihm hin; er
## folgt mit Verzögerung auf dem Boden und zieht erst bei Bewegung nach). Sichtbar nur mit
## Stämmen und zu Fuß.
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
## Karren: Abstand hinter den Füßen (m: Ziel, Min., Max.), Stämme je Lage, Lagen-Abstand, Größe.
const CART_BEHIND: float = 1.6
const CART_MIN_DIST: float = 1.25
const CART_MAX_DIST: float = 2.4
## Federstärke von Position und Zugrichtung (1/s); ab TRAIL_SPEED (m/s) zieht er nach.
const CART_FOLLOW: float = 5.0
const CART_TURN: float = 3.5
const TRAIL_SPEED: float = 0.3
## Springt der Spieler weiter weg (Teleport), setzt sich der Karren sofort hinter ihn.
const CART_SNAP_DIST: float = 6.0
const CART_PER_LAYER: int = 4
const CART_LOG_SCALE: float = 0.42
const CART_LAYER: float = 0.2
## Ab dieser Geschwindigkeit (m/s) rollt der Karren.
const ROLL_SPEED: float = 0.4

## Waren (Bretter usw.) auf der Trage: höchstens so viele Stücke werden gezeigt, Größe und Gut.
const GOODS_SHOWN: int = 6
const GOODS_SCALE: float = 0.9
const GOODS_MODEL_PREFIX: String = "goods/good_"

## Zahl der Stämme und Trage-Stufe (0 Trage, 1 Tragegurt, 2 Handkarren).
var carried: int = 0
var stage: int = 0
## Zahl der Waren auf der Trage und ihr Gut ("" = keine).
var goods: int = 0
var goods_good: String = ""

var _shoulder: Node3D = null
var _carrier: Node3D = null
var _cart: Node3D = null
var _carrier_logs: Array[MeshInstance3D] = []
var _cart_logs: Array[MeshInstance3D] = []
var _goods_mi: Array[MeshInstance3D] = []
var _cart_wanted: bool = false
var _cart_snap: bool = true
## Richtung vom Spieler zum Karren (waagerecht, normiert) und dessen Lage im Rig-Raum.
var _trail_dir: Vector2 = Vector2(0.0, 1.0)
var _cart_pos: Vector3 = Vector3.ZERO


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
		for k: int in GOODS_SHOWN:
			var gi: MeshInstance3D = MeshInstance3D.new()
			gi.scale = Vector3.ONE * GOODS_SCALE
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var gslot: Node3D = _carrier.find_child("log_%d" % (k % 3 + 1), true, false) as Node3D
			var gat: Vector3 = gslot.position if gslot != null else Vector3(0.0, -0.4, 0.4)
			# Waren liegen über den Stämmen der Plätze, die Lagen darüber leicht versetzt.
			gi.position = gat + Vector3(0.0, 0.12 + 0.13 * floorf(k / 3.0), 0.0)
			gi.rotation.y = PI * 0.5
			_carrier.add_child(gi)
			_goods_mi.append(gi)
	if ResourceLoader.exists(CART_MODEL):
		_cart = (load(CART_MODEL) as PackedScene).instantiate() as Node3D
		_cart.name = "HandCart"
		# Paket Q (N1): Räder neben den Kasten, Griffstange weg.
		CartModel.fix(_cart)
		AssetMeshes.toonify(_cart)
		# Griff (Modell −Z) zum Spieler; der Karren steht für sich im Raum (top_level) und
		# folgt dem Spieler in [method _process].
		_cart.top_level = true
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
func set_load(
	n: int, p_stage: int, on_foot: bool = true, p_goods: int = 0, p_good: String = ""
) -> void:
	carried = n
	stage = p_stage
	_set_goods(p_goods, p_good)
	var cart_on: bool = on_foot and n > 0 and p_stage >= 2 and _cart != null
	var carrier_on: bool = on_foot and (n > 0 or goods > 0) and not cart_on
	if _shoulder != null:
		_shoulder.visible = carrier_on
	for k: int in _carrier_logs.size():
		_carrier_logs[k].visible = k < n
	if cart_on and not _cart_wanted:
		_cart_snap = true
	_cart_wanted = cart_on
	if _cart != null:
		_cart.visible = cart_on
	for k: int in _cart_logs.size():
		_cart_logs[k].visible = k < n


## Zeigt [param n] Waren des Guts [param good] auf der Trage (Modell `goods/good_<gut>`).
func _set_goods(n: int, good: String) -> void:
	if good != goods_good:
		goods_good = good
		var model: String = GOODS_MODEL_PREFIX + good
		var mesh: ArrayMesh = FactoryMeshes.mesh(model) if good != "" else null
		for gi: MeshInstance3D in _goods_mi:
			gi.mesh = mesh
	goods = n
	for k: int in _goods_mi.size():
		_goods_mi[k].visible = k < n and goods_good != ""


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


## Setzt den Karren sofort hinter den Spieler (Screenshots, Tests).
func snap_behind() -> void:
	_cart_snap = true
	_process(0.0)


func _process(delta: float) -> void:
	if _cart == null or not _cart_wanted:
		return
	var rig: PlayerRig = get_parent().get_parent() as PlayerRig if get_parent() != null else null
	if rig == null:
		return
	# Im Freiflug oder Fahrzeug bleibt er unsichtbar.
	var show_cart: bool = not rig.is_flying() and not rig.in_vehicle()
	_cart.visible = show_cart
	if not show_cart:
		_cart_snap = true
		return
	_update_cart(rig, delta)


## Zieht den Karren hinter dem Spieler her (Rig-Raum = Raum von [member PlayerRig.position]).
func _update_cart(rig: PlayerRig, delta: float) -> void:
	var player: Vector3 = rig.position
	var p2: Vector2 = Vector2(player.x, player.z)
	var vel: Vector3 = rig.motion.vel
	var v2: Vector2 = Vector2(vel.x, vel.z)
	var c2: Vector2 = Vector2(_cart_pos.x, _cart_pos.z)
	if _cart_snap or c2.distance_to(p2) > CART_SNAP_DIST:
		var fwd: Vector3 = rig.forward()
		_trail_dir = Vector2(-fwd.x, -fwd.z)
		c2 = p2 + _trail_dir * CART_BEHIND
		_cart_snap = false
	elif v2.length() > TRAIL_SPEED:
		var back: Vector3 = -rig.forward()
		var away: Vector2 = Vector2(back.x, back.z)
		var d: Vector2 = _trail_dir.lerp(away, 1.0 - exp(-CART_TURN * delta))
		if d.length() > 0.001:
			_trail_dir = d.normalized()
		var want: Vector2 = p2 + _trail_dir * CART_BEHIND
		c2 = c2.lerp(want, 1.0 - exp(-CART_FOLLOW * delta))
	# Abstand zum Spieler halten (kein Durchdringen, Deichsel bleibt in Reichweite).
	var off: Vector2 = c2 - p2
	var dist: float = off.length()
	if dist < 0.001:
		off = _trail_dir
		dist = 1.0
	c2 = p2 + off / dist * clampf(dist, CART_MIN_DIST, CART_MAX_DIST)
	var to_player: Vector2 = (p2 - c2).normalized()
	var gy: float = rig.motion.ground.height(c2.x, c2.y)
	# Steht der Spieler auf einer Fläche (Gebäude), bleibt der Karren auf seiner Höhe.
	if absf(gy - player.y) > 1.5:
		gy = player.y
	_cart_pos = Vector3(c2.x, gy, c2.y)
	var cart_basis: Basis = Basis(Vector3.UP, atan2(-to_player.x, -to_player.y))
	var parent: Node3D = rig.get_parent() as Node3D
	var frame: Transform3D = parent.global_transform if parent != null else Transform3D.IDENTITY
	_cart.global_transform = frame * Transform3D(cart_basis, _cart_pos)
