class_name FactoryAnimView
extends Node3D
## Betriebsanimation der Maschinen des Werks (Paket K3, Ursache F6; `docs/HOLZWIRTSCHAFT.md` 10.2).
## Die Teile des Werks sind statische MultiMeshes ([FactoryPartsView]); die Animationen in den
## Modellen (`work`, z. B. das Sägeblatt in `sawmill.glb`) liefen nie. Hier zeigen die nächsten
## laufenden Maschinen ([FactoryAnimPick]: Status laufend **oder gedrosselt**, also auch der
## Handbetrieb; höchstens [constant FactoryAnimPick.MAX_ANIM] im Umkreis
## [constant FactoryAnimPick.RANGE_M]) stattdessen eine eigene Szene aus einem Pool, die `work` in
## Schleife spielt; das Teil verschwindet im MultiMesh ([method FactoryPartsView.set_hidden]).
## Steht die Maschine, geht die Szene zurück in den Pool und das statische Modell kehrt zurück.
## Reine Ansicht: liest nur Karte und Simulation.

const REFRESH_S: float = 0.25
const ANIM_WORK: String = "work"
const ANIM_IDLE: String = "idle"

var fd: DefsFactory3.Factory3Def = null
var map: FactoryMap = null
var sim: FactorySim = null
var parts: FactoryPartsView = null
## false: die Animation steht (Screenshots halten so ein Bild an).
var running: bool = true

var _rev: int = -1
var _since: float = REFRESH_S
var _eye: Vector3 = Vector3.ZERO
## Kandidaten (Teil-IDs und Modell) mit Modell-Animation, bei Kartenänderung neu gebaut.
var _ids: PackedInt32Array = []
var _models: PackedStringArray = []
var _has_work: Dictionary[String, bool] = {}
var _scenes: Dictionary[String, PackedScene] = {}
var _pool: Dictionary[String, Array] = {}
var _active: Dictionary[int, Node3D] = {}
var _model_of: Dictionary[int, String] = {}


func bind(
	p_map: FactoryMap, p_sim: FactorySim, p_fd: DefsFactory3.Factory3Def, p_parts: FactoryPartsView
) -> void:
	map = p_map
	sim = p_sim
	fd = p_fd
	parts = p_parts
	_rev = -1


func update(dt: float, eye: Vector3) -> void:
	if map == null or sim == null or parts == null:
		return
	_eye = eye
	if map.rev != _rev:
		_rebuild()
		_since = REFRESH_S
	_since += dt
	if _since >= REFRESH_S:
		_since = 0.0
		refresh()


## Zahl der gerade animierten Maschinen (Tests).
func animating() -> int:
	return _active.size()


## Teile mit laufender Szene (Tests).
func active_ids() -> PackedInt32Array:
	return PackedInt32Array(_active.keys())


## Liest die Zustände aus der Simulation und stellt die Szenen nach.
func refresh() -> void:
	var stats: PackedInt32Array = PackedInt32Array()
	var dists: PackedFloat32Array = PackedFloat32Array()
	var anim: PackedByteArray = PackedByteArray()
	for i: int in _ids.size():
		var id: int = _ids[i]
		var s: int = sim.slot_of.get(id, -1)
		stats.append(sim.m_stat[s] if s >= 0 and sim.n_kind[s] == FactorySim.K_MACHINE else 0)
		dists.append(parts.xf_of(id).origin.distance_to(_eye))
		anim.append(1)
	var chosen: PackedInt32Array = FactoryAnimPick.pick(stats, dists, anim)
	var want: Dictionary[int, float] = {}
	for k: int in chosen:
		want[_ids[k]] = _speed_of(_ids[k], stats[k])
	for id: int in _active.keys():
		if not want.has(id):
			_release(id)
	for id: int in want:
		if not _active.has(id):
			_acquire(id)
		_set_speed(id, want[id])
	parts.set_hidden(PackedInt32Array(_active.keys()))


## Tempo der Animation von Teil [param id] (Auslastung aus Netz und Handkraft wie in der Sim).
func _speed_of(id: int, stat: int) -> float:
	var s: int = sim.slot_of.get(id, -1)
	if s < 0:
		return 0.0
	var net: int = sim.m_net[s]
	var ph: int = maxi(sim.phi[net] if net >= 0 else 0, sim.m_hand[s])
	return FactoryAnimPick.speed(stat, ph)


func _rebuild() -> void:
	_rev = map.rev
	for id: int in _active.keys():
		_release(id)
	_ids = PackedInt32Array()
	_models = PackedStringArray()
	for p: FactoryMap.Part in map.parts_sorted():
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null or not def.is_machine() or def.model == "":
			continue
		if not _animatable(def.model):
			continue
		_ids.append(p.id)
		_models.append(def.model)
		_model_of[p.id] = def.model


## true, wenn das Modell eine `work`-Animation hat (einmal je Modell geprüft).
func _animatable(model: String) -> bool:
	if _has_work.has(model):
		return _has_work[model]
	var ok: bool = false
	if FactoryMeshes.exists(model):
		var packed: PackedScene = load(FactoryMeshes.path_of(model)) as PackedScene
		if packed != null:
			var probe: Node = packed.instantiate()
			for ap: Node in probe.find_children("*", "AnimationPlayer", true, false):
				if (ap as AnimationPlayer).has_animation(ANIM_WORK):
					ok = true
			probe.free()
			_scenes[model] = packed
	_has_work[model] = ok
	return ok


func _acquire(id: int) -> void:
	var model: String = _model_of[id]
	var avail: Array = _pool.get(model, [])
	var node: Node3D = avail.pop_back() if not avail.is_empty() else _instantiate(model)
	_pool[model] = avail
	if node == null:
		return
	var xf: Transform3D = parts.xf_of(id)
	var flip: Basis = Basis.IDENTITY
	if parts.is_mirrored(id):
		flip = Basis.from_scale(Vector3(-1.0, 1.0, 1.0))
	node.transform = Transform3D(xf.basis * flip, xf.origin)
	node.visible = true
	var ap: AnimationPlayer = _player(node)
	if ap != null:
		ap.play(ANIM_WORK)
		ap.seek(randf() * ap.current_animation_length, true)
	_active[id] = node


func _release(id: int) -> void:
	var node: Node3D = _active.get(id)
	_active.erase(id)
	if node == null:
		return
	var ap: AnimationPlayer = _player(node)
	if ap != null:
		ap.stop()
	node.visible = false
	var model: String = _model_of.get(id, "")
	var avail: Array = _pool.get(model, [])
	avail.append(node)
	_pool[model] = avail


func _set_speed(id: int, speed: float) -> void:
	var node: Node3D = _active.get(id)
	var ap: AnimationPlayer = _player(node) if node != null else null
	if ap != null:
		ap.speed_scale = speed if running else 0.0


func _player(node: Node) -> AnimationPlayer:
	var found: Array[Node] = node.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


func _instantiate(model: String) -> Node3D:
	var packed: PackedScene = _scenes.get(model)
	if packed == null:
		return null
	var node: Node3D = packed.instantiate() as Node3D
	if node == null:
		return null
	AssetMeshes.toonify(node)
	var ap: AnimationPlayer = _player(node)
	if ap != null and ap.has_animation(ANIM_WORK):
		ap.get_animation(ANIM_WORK).loop_mode = Animation.LOOP_LINEAR
	add_child(node)
	return node
