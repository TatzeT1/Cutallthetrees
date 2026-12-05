class_name CrewPending
extends RefCounted
## Darstellung der Warteliste ([CrewFellQueue], Paket K3, Ursache F9): Bäume, die im Sichtkreis
## der Einsatzstellen fällig werden, bleiben als eigene Instanz stehen (im Wald-Puffer reserviert,
## [method ForestStreamer.set_reserved]), bis eine Figur sie nimmt ([method take]) und fällt. Die
## übrigen fälligen Bäume verschwinden mit der Fall-Welle ([code]fall_zone[/code] im Shader: im
## Sichtkreis kippt nichts mehr von selbst). Die Klasse hängt an [CrewView]; die Ansicht ruft nur
## [method update], [method take], [method release], [method reset] und [method shift] auf.

## Sichtkreis um jede Einsatzstelle (m): derselbe Umkreis wie die Baum-Suche, damit der
## Zwischenspeicher ([ClaimCache]) die Liste teilt.
const ZONE_R: float = CrewPlan.CLAIM_RADIUS
## Toleranz (m) um Standplatz und Stammradius, in der ein Fäller als „am Stamm“ gilt.
const FELLER_SLACK_M: float = 2.5
const NEAR_MODEL_M: float = 60.0
const SHADOW_M: float = 40.0

var queue: CrewFellQueue = CrewFellQueue.new()
## Weltrate (Bäume/s) für den Vorlauf, von der Ansicht gesetzt.
var world_rate: float = 0.0
## Fäll-Mindestzeiten der Arten (Daten `felling`, [FellTiming]); null = Standardwerte.
var felling: DefsFelling.FellingDef = null
## Blickrichtung der Kamera (waagrecht), von der Welt gesetzt: Was der Spieler sieht, wartet.
var view_fwd: Vector3 = Vector3.FORWARD

var _nodes: Dictionary[int, Node3D] = {}
## Von einer Figur genommene Bäume, die noch von hier reserviert sind (bis Fall oder Freigabe).
var _owned: Dictionary[int, bool] = {}
var _now: float = 0.0


## Neue fällige Bäume im Sichtkreis aufnehmen, Abgelaufene verabschieden ([param dt] s).
func update(v: CrewView, dt: float) -> void:
	var s: ForestStreamer = v.streamer
	if s == null or v.sites.is_empty() or v.units.is_empty():
		if not queue.pending.is_empty():
			reset(v)
		return
	_now += dt
	var cam: Camera3D = v.get_viewport().get_camera_3d() if v.is_inside_tree() else null
	if cam != null:
		view_fwd = -cam.global_basis.z
	var f: float = s.front_eff
	var win: Vector2 = queue.advance_window(f + CrewFellQueue.lookahead(world_rate))
	_reconcile(v)
	var seen: Dictionary[int, bool] = {}
	var found: Array[ForestCells.TreeInfo] = []
	for site: Vector2 in v.sites:
		var e: ClaimCache.Entry = v.claim_cache.entry(s.cells, site.x, site.y, ZONE_R, f)
		if e == null:
			continue
		for t: ForestCells.TreeInfo in CrewFellQueue.due_between(e.trees, win.x, win.y):
			if seen.has(t.key()):
				continue
			if Vector2(t.wx, t.wz).distance_squared_to(site) > ZONE_R * ZONE_R:
				continue
			if s.hand != null and s.hand.is_felled(t.key(), t.wx, t.wz):
				continue
			seen[t.key()] = true
			found.append(t)
	var added: Array[ForestCells.TreeInfo] = queue.offer(
		found, dt, _now, maxf(capacity(v), CrewFellQueue.CAPACITY_PER_UNIT), v._taken, seen_by(v)
	)
	for t: ForestCells.TreeInfo in added:
		s.set_reserved(t.key(), true)
		v._taken[t.key()] = true
		_nodes[t.key()] = _make_node(v, t)
	for t: ForestCells.TreeInfo in queue.expire(_now, seen_by(v)):
		_drop(v, t)


## Der nächste wartende Baum für eine Figur bei [param pos]; er bleibt für sie reserviert.
func take(pos: Vector2) -> ForestCells.TreeInfo:
	var t: ForestCells.TreeInfo = queue.take_nearest(pos, 70.0)
	if t == null:
		return null
	_free_node(t.key())
	_owned[t.key()] = true
	return t


## Die Figur gibt den genommenen Baum [param t] zurück (unerreichbar): Reservierung aufheben.
func release(v: CrewView, t: ForestCells.TreeInfo) -> void:
	if _owned.erase(t.key()):
		v.streamer.set_reserved(t.key(), false)


## Prüfer „sieht der Spieler diesen Baum?“ ([FellTiming.seen], Sichtweite und Sichtkegel).
func seen_by(v: CrewView) -> Callable:
	return func(t: ForestCells.TreeInfo) -> bool:
		return FellTiming.seen(v._cam, view_fwd, v._local(t.wx, t.wy, t.wz))


## Der Fäller von [param m] ist nicht am Stamm (Einsatzstelle gesprungen): Sieht der Spieler den
## Baum, geht er zurück in die Warteschlange (true), sonst darf er still verschwinden (false).
func hand_back(v: CrewView, m: CrewView.Member) -> bool:
	var t: ForestCells.TreeInfo = m.held.info
	if not seen_by(v).call(t) as bool:
		return false
	var item: CrewFellQueue.Item = CrewFellQueue.Item.new()
	item.tree = t
	item.since = _now
	queue.pending[t.key()] = item
	_nodes[t.key()] = _make_node(v, t)
	_owned.erase(t.key())
	# Der Baum bleibt reserviert und wartet auf den nächsten Fäller.
	m.held.pivot.queue_free()
	m.held = null
	m.pending_fall = false
	return true


## Ablauf-Kennwerte der Art [param kind] mit der Mindestzeit aus den Daten.
func params_of(kind: CrewPlan.Kind) -> CrewTask.Params:
	return CrewTask.params_for(kind, FellTiming.min_work(kind, felling))


## Leistung (Bäume/s) der Einheiten, die Bäume fällen ([FellTiming.capacity]): so schnell
## darf die sichtbare Rodungsfront höchstens vorrücken.
static func capacity(v: CrewView) -> float:
	var kinds: Array[int] = []
	for u: CrewPlan.Unit in v.units:
		if CrewPlan.KINDS[u.kind]["claims"] as bool:
			kinds.append(int(u.kind))
	return FellTiming.capacity(kinds, v.pending.felling)


## true, wenn [param m] am Stamm seines Baums steht (Arbeit oder Fall): Nur dann fällt er mit
## Animation, jeder fallende Baum hat einen sichtbaren Fäller.
static func feller_at_tree(m: CrewView.Member) -> bool:
	if m.held == null:
		return false
	if m.task.state != CrewTask.State.WORK and m.task.state != CrewTask.State.FELL:
		return false
	var tree: Vector2 = Vector2(m.held.info.wx, m.held.info.wz)
	var reach: float = m.task.params.stand_dist + m.held.info.trunk_radius() + FELLER_SLACK_M
	return m.task.pos.distance_to(tree) <= reach


## Alles verwerfen (Teleport, Laden).
func reset(v: CrewView) -> void:
	for key: int in queue.pending.keys():
		v.streamer.set_reserved(key, false)
		v._taken.erase(key)
	for key: int in _owned.keys():
		v.streamer.set_reserved(key, false)
	_owned.clear()
	queue.clear()
	_clear_nodes()


## Der Render-Ursprung wurde verlagert: Knoten nachziehen.
func shift(v: CrewView) -> void:
	for key: int in _nodes.keys():
		var item: CrewFellQueue.Item = queue.pending.get(key)
		if item != null:
			_nodes[key].position = v._local(item.tree.wx, item.tree.wy, item.tree.wz)


## Zähler für Diagnose und Tests: Mitglieder ohne Ziel, am Baum wartende, arbeitende, gehende.
static func diag(v: CrewView) -> Dictionary:
	var out: Dictionary = {"no_target": 0, "waiting_due": 0, "working": 0, "walking": 0}
	for m: CrewView.Member in v._members.values():
		if not (CrewPlan.KINDS[m.unit.kind]["claims"] as bool):
			continue
		if m.held == null:
			out["no_target"] = (out["no_target"] as int) + 1
		elif m.task.state == CrewTask.State.WORK:
			var k: String = "working" if m.held.info.rank < v.streamer.front_eff else "waiting_due"
			out[k] = (out[k] as int) + 1
		elif m.task.state == CrewTask.State.WALK:
			out["walking"] = (out["walking"] as int) + 1
	return out


## Knoten und Reservierungen mit der Warteliste abgleichen (Sprung, Spieler fällt selbst).
func _reconcile(v: CrewView) -> void:
	for key: int in _nodes.keys():
		var item: CrewFellQueue.Item = queue.pending.get(key)
		if item == null:
			v.streamer.set_reserved(key, false)
			v._taken.erase(key)
			_free_node(key)
		elif v.streamer.hand != null and v.streamer.hand.is_felled(key, item.tree.wx, item.tree.wz):
			queue.pending.erase(key)
			_drop(v, item.tree)
	for key: int in _owned.keys():
		if not v._taken.has(key):
			_owned.erase(key)


func _drop(v: CrewView, t: ForestCells.TreeInfo) -> void:
	v.streamer.set_reserved(t.key(), false)
	v._taken.erase(t.key())
	_free_node(t.key())


func _free_node(key: int) -> void:
	if _nodes.has(key):
		_nodes[key].queue_free()
		_nodes.erase(key)


func _clear_nodes() -> void:
	for key: int in _nodes.keys():
		_free_node(key)


func _make_node(v: CrewView, t: ForestCells.TreeInfo) -> Node3D:
	var s: ForestStreamer = v.streamer
	var at: Vector3 = v._local(t.wx, t.wy, t.wz)
	var dist: float = at.distance_to(v._cam)
	var mesh: Mesh = s.near_mesh_of(t) if dist < NEAR_MODEL_M else s.fall_mesh(t, v._cam)
	var pivot: Node3D = Node3D.new()
	pivot.name = "Wait%d" % t.key()
	pivot.position = at
	var mmi: MultiMeshInstance3D = FellingEffects.tree_instance(
		mesh, s.leaf_tint(t), s.tree_basis(t)
	)
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if dist < SHADOW_M
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	pivot.add_child(mmi)
	v.add_child(pivot)
	return pivot
