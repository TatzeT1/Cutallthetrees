class_name FleeingAnimals
extends Node3D
## Fliehende Tiere am Waldrand (Plan 2.4 „Welt-Feedback“, M3 Teil C): Wenn in Stufe 1–2
## Bäume fallen, springt ab und zu ein Tier aus den Paketen (Quaternius Animals, CC0; Rollen
## `fleeing_animals` in data/asset_map.json) im Blickfeld aus dem Unterholz und galoppiert
## in den Wald ([FleePath]). Die Animation des Pakets („Gallop“) läuft in Schleife.
##
## Häufigkeit: das erste Fällen einer Sitzung immer, danach mit Wahrscheinlichkeit
## [constant CHANCE] je Fäll-Ereignis, frühestens alle [constant COOLDOWN] s, höchstens
## [constant MAX_ALIVE] Tiere gleichzeitig.

const MAX_ALIVE: int = 3
const COOLDOWN: float = 7.0
const CHANCE: float = 0.4
## Laufzeit eines Tiers (s); am Ende schrumpft es kurz weg (im Wald verschwunden).
const RUN_TIME: float = 4.5
const VANISH_TIME: float = 0.35
## Grundgeschwindigkeit der Galopp-Animation (m/s bei Tempo 1).
const GALLOP_BASE_SPEED: float = 6.0

var map: AssetMap = null
## Weltkoordinate des lokalen Nullpunkts (gleitender Ursprung, M5.5): Die Wege rechnet
## [FleePath] relativ zur Mitte der Rodung (Welt-Ursprung).
var center_offset: Vector2 = Vector2.ZERO
## Gelände (M5.5 Teil 2): Tiere laufen auf der Geländehöhe; null = eben.
var terrain: Terrain = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _alive: Array[Runner] = []
var _cooldown: float = 0.0
var _spawned_once: bool = false
## Normierungsfaktor je Rolle (Modellhöhe -> height_m).
var _scale_of: Dictionary[String, float] = {}


## Ein laufendes Tier.
class Runner:
	extends RefCounted
	var node: Node3D
	var path: FleePath
	var t: float = 0.0
	var size: float = 1.0


func _init() -> void:
	name = "FleeingAnimals"
	_rng.seed = 4711


func _ready() -> void:
	if map == null:
		map = AssetMap.shared()


## Fäll-Ereignis am Waldrand: [param eye] Spielerposition, [param forward] Blickrichtung,
## [param edge_radius] Abstand der Waldkante zur Mitte. true, wenn ein Tier losläuft.
func notice_felling(eye: Vector3, forward: Vector3, edge_radius: float) -> bool:
	if _alive.size() >= MAX_ALIVE or _cooldown > 0.0:
		return false
	if _spawned_once and _rng.randf() >= CHANCE:
		return false
	return spawn(eye, forward, edge_radius)


## Lässt sofort ein Tier loslaufen (ohne Zufallsprüfung; Screenshots, Tests).
func spawn(eye: Vector3, forward: Vector3, edge_radius: float) -> bool:
	if map == null:
		map = AssetMap.shared()
	if map.fleeing_animals.is_empty():
		return false
	var weights: PackedFloat32Array = PackedFloat32Array()
	for a: AssetMap.Animal in map.fleeing_animals:
		weights.append(a.weight)
	var animal: AssetMap.Animal = map.fleeing_animals[AssetMap.pick_weighted(weights, _rng.randf())]
	var role: AssetMap.Role = map.role(animal.role)
	if role == null or not ResourceLoader.exists(role.model):
		return false
	var packed: PackedScene = load(role.model) as PackedScene
	if packed == null:
		return false
	var node: Node3D = packed.instantiate() as Node3D
	if node == null:
		return false
	AssetMeshes.toonify(node)
	var r: Runner = Runner.new()
	r.node = node
	r.size = _normalize(role, node)
	var speed: float = animal.speed * _rng.randf_range(0.9, 1.15)
	r.path = FleePath.plan(
		Vector2(eye.x, eye.z) + center_offset,
		Vector2(forward.x, forward.z),
		edge_radius,
		_rng.randf(),
		_rng.randf(),
		speed,
		RUN_TIME
	)
	node.name = "Animal%d" % get_child_count()
	add_child(node)
	_start_animation(node, role.animation, speed / GALLOP_BASE_SPEED)
	_alive.append(r)
	_place(r)
	_cooldown = COOLDOWN
	_spawned_once = true
	return true


## Zahl der laufenden Tiere.
func alive_count() -> int:
	return _alive.size()


## Spult alle Tiere auf [param t] s (Screenshots).
func seek(t: float) -> void:
	for r: Runner in _alive:
		r.t = clampf(t, 0.0, RUN_TIME)
		_place(r)


func clear() -> void:
	for r: Runner in _alive:
		r.node.queue_free()
	_alive.clear()


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _alive.is_empty():
		return
	var done: Array[Runner] = []
	for r: Runner in _alive:
		r.t += delta
		if r.path.is_done(r.t):
			done.append(r)
		else:
			_place(r)
	for r: Runner in done:
		r.node.queue_free()
		_alive.erase(r)


func _place(r: Runner) -> void:
	var w: Vector2 = r.path.position_at(r.t)
	var p: Vector2 = w - center_offset
	var y: float = terrain.height(w.x, w.y) if terrain != null else 0.0
	r.node.position = Vector3(p.x, y, p.y)
	r.node.rotation = Vector3(0.0, r.path.heading(), 0.0)
	var left: float = r.path.duration - r.t
	var s: float = r.size * clampf(left / VANISH_TIME, 0.0, 1.0)
	r.node.scale = Vector3.ONE * maxf(s, 1e-3)


## Skaliert auf height_m der Rolle (Höhe der Modelle in der Ruhepose); Ergebnis zwischengespeichert.
func _normalize(role: AssetMap.Role, node: Node3D) -> float:
	if not _scale_of.has(role.name):
		var top: float = 0.0
		for n: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			var xf: Transform3D = _local_transform(mi, node)
			var box: AABB = xf * mi.get_aabb()
			top = maxf(top, box.end.y)
		_scale_of[role.name] = role.height_m / top if top > 1e-4 else 1.0
	return _scale_of[role.name]


static func _local_transform(n: Node3D, root: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		var c3: Node3D = cur as Node3D
		if c3 != null:
			xf = c3.transform * xf
		cur = cur.get_parent()
	return xf


static func _start_animation(node: Node, anim: String, speed_scale: float) -> void:
	var players: Array[Node] = node.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var ap: AnimationPlayer = players[0] as AnimationPlayer
	if not ap.has_animation(anim):
		return
	var a: Animation = ap.get_animation(anim)
	a.loop_mode = Animation.LOOP_LINEAR
	ap.speed_scale = clampf(speed_scale, 0.5, 2.0)
	ap.play(anim)
