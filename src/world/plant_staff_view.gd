class_name PlantStaffView
extends Node3D
## Forst-Personal auf der Plantage (M5.10 B5, `docs/FORTSCHRITT.md` 7.4): Gärtner (Figur im
## Tagelöhner-Outfit mit Schaufel), Raupen-Kolonne (Pflanz-Raupe, Platzhalter-Modell: Bulldozer
## ohne Schild, bis das eigene Modell kommt) und Erntetrupps (Harvester-Figuren). Anzahl =
## angeheuert, je Art höchstens [constant MAX_SHOWN]; sie arbeiten in den Chunks der Plantage
## (Gärtner und Raupen im neuesten, Trupps im ältesten Chunk). Nur Darstellung.

const MAX_SHOWN: int = 12
const RANGE_M: float = 300.0
const SHOVEL: String = "res://assets/models/tools/gadgets/shovel.glb"
const BULLDOZER: String = "res://assets/models/vehicles/bulldozer.glb"
const HARVESTER: String = "res://assets/models/machines/harvester.glb"
## Tempo (m/s) und Pause am Ziel (s) je Art.
const SPEED: Dictionary[String, float] = {"gardener": 1.4, "crawler": 3.0, "harvest": 2.2}
const PAUSE: Dictionary[String, float] = {"gardener": 2.5, "crawler": 0.5, "harvest": 3.0}


## Eine Einheit.
class Unit:
	extends RefCounted
	var kind: String = "gardener"
	var index: int = 0
	var node: Node3D = null
	var anim: AnimationPlayer = null
	var pos: Vector2 = Vector2.ZERO
	var goal: Vector2 = Vector2.ZERO
	var pause: float = 0.0
	var chunk: Vector2i = Vector2i(-99999, -99999)
	var yaw: float = 0.0
	var current: String = ""
	var placed: bool = false


var terrain: Terrain = null
var units: Array[Unit] = []
var paused: bool = false

var _player: Vector2 = Vector2.ZERO
var _newest: Vector2i = Vector2i(-99999, -99999)
var _oldest: Vector2i = Vector2i(-99999, -99999)
var _has_work: bool = false
var _placeholder: bool = false


func build(p_terrain: Terrain) -> void:
	terrain = p_terrain
	name = "PlantStaff"


## True, wenn für die Raupe ein Platzhalter-Modell steht (kein eigenes Fahrzeug-Modell).
func uses_placeholder() -> bool:
	return _placeholder


func count(kind: String) -> int:
	var n: int = 0
	for u: Unit in units:
		if u.kind == kind:
			n += 1
	return n


func visible_count() -> int:
	var n: int = 0
	for u: Unit in units:
		if u.node != null and u.node.visible:
			n += 1
	return n


## Stand übernehmen: [param staff] = angeheuert (Art -> Anzahl), [param chunks] = Chunks der
## Plantage (neueste zuletzt).
func sync(staff: Dictionary, chunks: Array[Vector2i], player: Vector2) -> void:
	_player = player
	_has_work = not chunks.is_empty()
	if _has_work:
		_newest = chunks[chunks.size() - 1]
		_oldest = chunks[0]
	for kind: String in ["gardener", "crawler", "harvest"]:
		var want: int = mini(staff.get(kind, 0) as int, MAX_SHOWN)
		var have: int = count(kind)
		for i: int in range(have, want):
			var u: Unit = Unit.new()
			u.kind = kind
			u.index = i
			units.append(u)
		for i: int in range(units.size() - 1, -1, -1):
			var u2: Unit = units[i]
			if u2.kind == kind and u2.index >= want:
				if u2.node != null:
					u2.node.queue_free()
				units.remove_at(i)


func _process(delta: float) -> void:
	if paused or units.is_empty() or not _has_work:
		return
	var dt: float = minf(delta, 0.1)
	for u: Unit in units:
		_step(u, dt)


func _work_chunk(u: Unit) -> Vector2i:
	return _oldest if u.kind == "harvest" else _newest


func _random_point(u: Unit, chunk: Vector2i) -> Vector2:
	var size: float = ForestCells.CHUNK_SIZE
	var slot: int = floori(float(Time.get_ticks_msec()) / 5000.0)
	var h: int = absi(hash([u.index, u.kind, chunk.x, chunk.y, slot]))
	var fx: float = 0.1 + 0.8 * float(h % 1000) / 1000.0
	var fz: float = 0.1 + 0.8 * float(floori(float(h) / 1000.0) % 1000) / 1000.0
	return Vector2((chunk.x + fx) * size, (chunk.y + fz) * size)


func _step(u: Unit, dt: float) -> void:
	var chunk: Vector2i = _work_chunk(u)
	if chunk != u.chunk:
		u.chunk = chunk
		u.goal = _random_point(u, chunk)
		if not u.placed:
			u.placed = true
			u.pos = u.goal + Vector2(float(u.index) * 1.7, 0.0)
		u.pause = 0.0
	var anim: String = "idle"
	if u.pause > 0.0:
		u.pause -= dt
		if u.pause <= 0.0:
			u.goal = _random_point(u, chunk)
	else:
		var to: Vector2 = u.goal - u.pos
		var step: float = SPEED[u.kind] * dt
		if to.length() <= step:
			u.pos = u.goal
			u.pause = PAUSE[u.kind]
		else:
			u.pos += to.normalized() * step
			u.yaw = atan2(-to.x, -to.y)
			anim = "walk"
	_show(u, anim)


func _show(u: Unit, anim: String) -> void:
	var near: bool = u.pos.distance_to(_player) <= RANGE_M
	if not near:
		if u.node != null:
			u.node.visible = false
		return
	if u.node == null:
		_make(u)
	if u.node == null:
		return
	u.node.visible = true
	var y: float = terrain.height(u.pos.x, u.pos.y) if terrain != null else 0.0
	u.node.position = Vector3(u.pos.x, y, u.pos.y)
	u.node.rotation.y = u.yaw
	var want: String = anim
	if u.kind != "gardener":
		want = "Drive" if anim == "walk" else "Idle"
	if u.anim != null and want != u.current and u.anim.has_animation(want):
		u.current = want
		u.anim.get_animation(want).loop_mode = Animation.LOOP_LINEAR
		u.anim.play(want)


func _make(u: Unit) -> void:
	match u.kind:
		"gardener":
			var fig: Node3D = VehicleModels.character(0)
			if fig == null:
				return
			add_child(fig)
			u.node = fig
			u.anim = VehicleModels.player_of(fig)
			var hand: Node3D = fig.find_child("hand_r", true, false) as Node3D
			if hand != null and ResourceLoader.exists(SHOVEL):
				var shovel: Node3D = (load(SHOVEL) as PackedScene).instantiate() as Node3D
				AssetMeshes.toonify(shovel)
				hand.add_child(shovel)
		"crawler":
			# Platzhalter: Bulldozer ohne Schild, bis das Modell der Pflanz-Raupe vorliegt.
			_placeholder = true
			u.node = CrewFigures.machine(BULLDOZER, 0.85)
			if u.node != null:
				add_child(u.node)
				u.anim = VehicleModels.player_of(u.node)
				var blade: Node = u.node.find_child("blade*", true, false)
				if blade is Node3D:
					(blade as Node3D).visible = false
		"harvest":
			u.node = CrewFigures.machine(HARVESTER)
			if u.node != null:
				add_child(u.node)
				u.anim = VehicleModels.player_of(u.node)
