class_name CrewView
extends Node3D
## Sichtbare Belegschaft an der Rodungsfront nahe dem Spieler (M5.5 Teil 4, „CrewDirector“,
## Konzept 5.1–5.5): animierte Tagelöhner, Kettensägen-Trupps, Bulldozer, Harvester,
## Anzugträger, Drohnen, Schreitroboter, dazu Holz-Lkw und Kolonnen auf der nächsten
## Hauptstraße, Flammensaum, Orbitallaser und Nanobot-Schwarm.
##
## Welche Einheiten es gibt und welchen Baum sie bearbeiten, rechnet [CrewPlan] (reine Logik);
## jeder Ablauf ist ein [CrewTask]. Hier wird nur dargestellt:
## - Ein beanspruchter Baum fehlt in den Listen des [ForestStreamer] ([method
##   ForestStreamer.set_reserved]) und steht als eigene Instanz hier: Er wackelt bei jedem
##   Hieb, die Kerbe wächst, und er fällt (über [FellingEffects], weg von der Figur), sobald die
##   Arbeit erledigt ist. Danach bleibt er reserviert, bis die Fall-Welle an ihm vorbei ist
##   (sonst kippte er ein zweites Mal).
## - Animationsbudget (Konzept 5.5): höchstens [constant CrewPlan.SKELETON_BUDGET] Skelette
##   (die nächsten), ab 30 m jedes zweite, ab 60 m jedes vierte Bild animiert, jenseits 220 m
##   keine Figuren; Lkw, ferne Drohnen, Flammen und Strahlen als MultiMesh.
## - Ton: Axthiebe als 3D-Geräusch, Kettensägen und Motoren als 3D-Schleifen an den nächsten
##   arbeitenden Einheiten ([method AudioManager.set_crew_loops]).
## Positionen sind Welt-x/z ([CrewTask]); gezeichnet wird lokal zum [WorldOrigin].

## Spieler muss so weit (m) gelaufen sein, bis die Einsatzstellen neu bestimmt werden.
const SITE_STEP: float = 10.0
## Neue Ziele je Bild (verteilt die Suche über mehrere Bilder).
const CLAIMS_PER_FRAME: int = 2
## Hindernisse (Stämme) um gehende Figuren alle … s neu.
const OBSTACLE_REFRESH: float = 0.3
const OBSTACLE_RADIUS: float = 3.5
## Drohnen: so viele als animierte Szene (die nächsten), Flughöhe über der Krone (m).
const DRONE_SCENES: int = 8
const DRONE_HOVER: float = 4.5
## Flammen je Brandstelle, Länge des Saums (m).
const FLAMES_PER_SITE: int = 12
const FLAME_SPAN: float = 36.0
## Orbitallaser: Länge (m) und Wanderweite entlang der Front (m).
const LASER_LENGTH: float = 2600.0
const LASER_WANDER: float = 45.0
## Ton: Reichweite (m) der Schleifen; Axthiebe hörbar bis.
const LOOP_RANGE: float = 140.0
const HIT_SOUND_RANGE: float = 70.0
## Figuren werfen nur bis zu dieser Entfernung (m) Schatten (Draw-Calls im Schattenpass).
const SHADOW_RANGE: float = 25.0
## Kerbe: Höhe am Stamm (Anteil der Stammhöhe 6 m bei Skalierung 1).
const NOTCH_HEIGHT: float = 0.75
## Wackeln eines getroffenen Baums: Ausschlag (rad), Feder, Dämpfung.
const SHAKE_KICK: float = 0.045
const SHAKE_SPRING: float = 90.0
const SHAKE_DAMP: float = 9.0
const BARK_CUT: Color = Color(0.96, 0.84, 0.6)

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var streamer: ForestStreamer = null
var effects: FellingEffects = null
var pattern: ClearingPattern = null
## Einheiten (zuletzt geplant) und Einsatzstellen (Welt-x/z).
var units: Array[CrewPlan.Unit] = []
var sites: Array[Vector2] = []
## Widerstand aktiv: alle stehen herum.
var blocked: bool = false
var blockade: bool = false
var rho: float = 0.0
## false: nichts bewegt sich (Screenshots halten so ein Bild an).
var running: bool = true
## Statistik (Tests, Benchmark).
var trees_felled: int = 0
var hits: int = 0
var skeletons_visible: int = 0
## Grafik „Niedrig“ (M5.5 Teil 6): Figuren ab 30 m nur jedes vierte Bild animiert.
var stop_motion: bool = false

var _members: Dictionary[int, Member] = {}
var _order: Array[int] = []
var _taken: Dictionary[int, bool] = {}
var _retired: Dictionary[int, float] = {}
var _cam: Vector3 = Vector3.ZERO
var _player_w: Vector2 = Vector2.ZERO
var _sites_at: Vector2 = Vector2(INF, INF)
var _sites_rho: float = -1.0
var _time: float = 0.0
var _frame: int = 0
var _truck_mm: MultiMeshInstance3D
var _convoy_mm: MultiMeshInstance3D
var _drone_mm: MultiMeshInstance3D
var _beam_mm: MultiMeshInstance3D
var _flame_mm: MultiMeshInstance3D
var _smoke_mm: MultiMeshInstance3D
var _laser_mm: MultiMeshInstance3D
var _glitter: Array[CPUParticles3D] = []
var _blockade_node: Node3D
var _notch_mesh: ArrayMesh
var _dozer_mesh: Mesh
var _spokes: PackedFloat64Array = PackedFloat64Array()
## Nach [method reset]: Mitglieder an die (neu bestimmten) Stellen setzen.
var _respawn: bool = false


## Ein Mitglied der Belegschaft (Einheit, Ablauf, Darstellung).
class Member:
	extends RefCounted
	var unit: CrewPlan.Unit
	var task: CrewTask
	var node: Node3D
	var held: Held
	var variant: int = 0
	var obstacles: PackedVector3Array = PackedVector3Array()
	var obstacle_age: float = 99.0
	var carry: bool = false
	var stride_acc: float = 0.0
	var dist: float = 0.0
	var pending_fall: bool = false
	var since_fell: int = 0
	## Geometrie der Figur (Schatten nur in der Nähe) und aktueller Schatten-Zustand.
	var geoms: Array[GeometryInstance3D] = []
	var shadow: bool = true


## Ein beanspruchter Baum, den die Crew selbst zeichnet.
class Held:
	extends RefCounted
	var info: ForestCells.TreeInfo
	var pivot: Node3D
	var notch: MeshInstance3D
	var mesh: Mesh
	var tint: Color = Color.WHITE
	var basis: Basis = Basis.IDENTITY
	var shake: float = 0.0
	var shake_v: float = 0.0
	var axis: Vector3 = Vector3.RIGHT
	var progress: float = 0.0


func _init() -> void:
	name = "Crews"


## Verbindet die Darstellung mit Welt und Wald.
func setup(
	p_origin: WorldOrigin, p_terrain: Terrain, p_streamer: ForestStreamer, p_effects: FellingEffects
) -> void:
	origin = p_origin
	terrain = p_terrain
	streamer = p_streamer
	effects = p_effects
	pattern = p_streamer.cells.pattern
	_spokes = pattern.spoke_angles
	_notch_mesh = CrewProps.notch_mesh()
	_dozer_mesh = AssetMeshes.mesh_for("extra_bulldozer")
	_truck_mm = CrewProps.make_mm(self, "Trucks", AssetMeshes.mesh_for("extra_timber_truck"), 12)
	_convoy_mm = CrewProps.make_mm(self, "Convoy", AssetMeshes.mesh_for("extra_pickup"), 20)
	_drone_mm = CrewProps.make_mm(self, "DronesFar", AssetMeshes.mesh_for("crew_drone"), 40)
	_beam_mm = CrewProps.make_mm(self, "DroneBeams", MachineExtrasView.laser_mesh(), 40)
	_flame_mm = CrewProps.make_mm(
		self, "Flames", CrewProps.flame_mesh(), FLAMES_PER_SITE * CrewPlan.SITE_COUNT
	)
	_smoke_mm = CrewProps.make_mm(
		self, "Smoke", MachineExtrasView.smoke_mesh(), CrewPlan.SITE_COUNT * 2
	)
	_laser_mm = CrewProps.make_mm(self, "OrbitalLasers", MachineExtrasView.laser_mesh(), 5)
	for i: int in CrewPlan.SITE_COUNT:
		_glitter.append(CrewProps.glitter(self, i))
	_blockade_node = CrewProps.blockade(self)


## Neuer Plan aus dem Spielstand (bei jedem Takt; billig, solange sich nichts ändert).
func update_plan(state: GameState, rate: float, p_rho: float, resistance: String) -> void:
	rho = p_rho
	blocked = resistance != ""
	blockade = resistance == "blockade"
	if state == null or not (p_rho > 0.0) or is_inf(p_rho):
		_apply_units([])
		return
	_refresh_sites()
	_apply_units(CrewPlan.plan(state, rate, p_rho, maxi(sites.size(), 1)))
	if _respawn and not sites.is_empty():
		_respawn = false
		for m: Member in _members.values():
			m.task.pos = _spawn_point(m.unit)
	if streamer != null:
		var burn: Array[Vector2] = []
		for u: CrewPlan.Unit in units:
			if u.kind == CrewPlan.Kind.BURN and u.site < sites.size():
				burn.append(sites[u.site])
		streamer.char_sites = burn


## Kamera (lokal) und Spieler (Welt) für Einsatzstellen, Sichtweiten und Budget.
func follow(eye: Vector3, player_wx: float, player_wz: float) -> void:
	_cam = eye
	_player_w = Vector2(player_wx, player_wz)


## Alles zurücksetzen (Teleport, Laden, Sprung): Bäume freigeben, Figuren an die Stellen.
func reset() -> void:
	for id: int in _members.keys():
		_release(_members[id], false)
	for key: int in _retired.keys():
		streamer.set_reserved(key, false)
	_retired.clear()
	_taken.clear()
	_sites_at = Vector2(INF, INF)
	_respawn = true
	for m: Member in _members.values():
		m.task.drop()
		m.carry = false


## Der Render-Ursprung wurde verlagert (Positionen sind Welt-x/z, nur Knoten nachziehen).
func shift_origin(_delta: Vector3) -> void:
	for m: Member in _members.values():
		if m.held != null:
			m.held.pivot.position = _local(m.held.info.wx, m.held.info.wy, m.held.info.wz)


## Zahl der Mitglieder je Art (Tests, Screenshots).
func member_count(kind: int = -1) -> int:
	var n: int = 0
	for m: Member in _members.values():
		if kind < 0 or int(m.unit.kind) == kind:
			n += 1
	return n


## Mitglieder, die gerade arbeiten (hacken, sägen, greifen, lasern).
func working_count() -> int:
	var n: int = 0
	for m: Member in _members.values():
		if m.task.state == CrewTask.State.WORK and m.held != null:
			n += 1
	return n


## Von Crews gerade bearbeitete Bäume.
func held_count() -> int:
	var n: int = 0
	for m: Member in _members.values():
		if m.held != null:
			n += 1
	return n


## Mitglieder im Leerlauf wegen Widerstand.
func blocked_count() -> int:
	var n: int = 0
	for m: Member in _members.values():
		if m.task.state == CrewTask.State.BLOCKED:
			n += 1
	return n


## Ort (lokal) und Blickrichtung zum Beobachten einer arbeitenden Einheit der Art
## [param kind]: [Position der Einheit, Stammfuß ihres Baums]; leer, wenn keine arbeitet.
func watch_point(kind: CrewPlan.Kind) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id: int in _order:
		var m: Member = _members[id]
		if m.unit.kind == kind and m.held != null:
			if kind == CrewPlan.Kind.DRONE:
				out.append(_drone_transform(m).origin)
			else:
				out.append(_local(m.task.pos.x, _ground(m.task.pos), m.task.pos.y))
			out.append(_local(m.held.info.wx, m.held.info.wy, m.held.info.wz))
			return out
	return out


## Spult alle Abläufe um [param seconds] in kleinen Schritten vor (Screenshots, Tests),
## ohne dass Bäume fällig werden (die Simulation steht).
func fast_forward(seconds: float, step: float = 0.05) -> void:
	var t: float = 0.0
	while t < seconds:
		_tick(step)
		t += step


## Lässt den Baum der ersten arbeitenden Einheit der Art [param kind] sofort fallen
## (Screenshots: „Baum im Fall neben einer Crew“). true, wenn einer fiel.
func force_fall(kind: CrewPlan.Kind) -> bool:
	for id: int in _order:
		var m: Member = _members[id]
		if m.unit.kind == kind and m.held != null:
			return _fell(m)
	return false


## Dreiecke aller sichtbaren Crews (Leistungsbudget).
func visible_triangles() -> int:
	var total: int = 0
	for m: Member in _members.values():
		if m.node != null and m.node.visible:
			var tris_m: int = m.node.get_meta("tris", 0)
			total += tris_m
		if m.held != null and m.held.pivot.visible:
			total += AssetMeshes.triangle_count(m.held.mesh)
	for mmi: MultiMeshInstance3D in [
		_truck_mm, _convoy_mm, _drone_mm, _beam_mm, _flame_mm, _smoke_mm, _laser_mm
	]:
		if mmi.visible:
			var tris: int = AssetMeshes.triangle_count(mmi.multimesh.mesh)
			total += tris * mmi.multimesh.visible_instance_count
	return total


func _process(delta: float) -> void:
	if not running:
		return
	_tick(minf(delta, 0.1))


func _tick(dt: float) -> void:
	_time += dt
	_frame += 1
	if streamer == null:
		return
	var f: float = streamer.felled_eff
	var claims: int = 0
	var skeletal: Array[Member] = []
	for id: int in _order:
		var m: Member = _members[id]
		m.dist = (
			Vector2(m.task.pos.x - origin.x - _cam.x, m.task.pos.y - origin.z - _cam.z).length()
		)
		if CrewPlan.is_skeletal(m.unit.kind):
			skeletal.append(m)
		claims += _step_member(m, dt, f, claims < CLAIMS_PER_FRAME)
	_budget(skeletal, dt)
	_place_machines(dt)
	_update_road(dt)
	_update_effects()
	_update_audio()
	_release_retired()
	_blockade_node.visible = blockade and not sites.is_empty()
	if _blockade_node.visible:
		_place_blockade()


## Ein Mitglied einen Schritt weiter; gibt 1 zurück, wenn es einen Baum gesucht hat.
func _step_member(m: Member, dt: float, f: float, may_claim: bool) -> int:
	var task: CrewTask = m.task
	var claimed: int = 0
	var claims_trees: bool = CrewPlan.KINDS[m.unit.kind]["claims"] as bool
	if m.pending_fall and m.held != null:
		_fell(m)
	if claims_trees:
		if task.needs_target() and may_claim and not blocked and m.dist < CrewPlan.MACHINE_RANGE:
			claimed = 1
			_claim(m, f)
	else:
		_follow_leader(m)
	var due: bool = false
	var gone: bool = false
	if m.held != null:
		var t: ForestCells.TreeInfo = m.held.info
		due = t.rank < f
		gone = streamer.hand.is_felled(t.key(), t.wx, t.wz)
	m.obstacle_age += dt
	if task.state == CrewTask.State.WALK and m.obstacle_age > OBSTACLE_REFRESH:
		m.obstacle_age = 0.0
		m.obstacles = _obstacles_at(task.pos, m.unit.kind)
	task.step(dt, due, gone, blocked, m.obstacles)
	if gone and m.held != null:
		_release(m, false)
	if blocked and m.held != null and due:
		# Stehen alle herum, fällt der fällige Baum ohne sie (sonst stünde er ewig).
		_fell(m)
	if task.hit_now:
		_on_hit(m)
	if task.fell_now and m.held != null:
		_fell(m)
	return claimed


func _claim(m: Member, f: float) -> void:
	if sites.is_empty():
		return
	var site: Vector2 = sites[m.unit.site % sites.size()]
	var t: ForestCells.TreeInfo = CrewPlan.claim(
		streamer.cells, streamer.hand, f, site.x, site.y, CrewPlan.CLAIM_RADIUS, _taken
	)
	if t == null:
		return
	_taken[t.key()] = true
	streamer.set_reserved(t.key(), true)
	m.held = _hold(t, m)
	m.task.assign(t.key(), Vector2(t.wx, t.wz))
	if m.unit.kind == CrewPlan.Kind.LABORER and m.since_fell >= 3:
		m.since_fell = 0


## Einweiser, Träger und Anzugträger folgen dem Säger bzw. den Tagelöhnern ihrer Stelle.
func _follow_leader(m: Member) -> void:
	var task: CrewTask = m.task
	var leader: Member = _leader_of(m)
	match m.unit.kind:
		CrewPlan.Kind.SPOTTER, CrewPlan.Kind.SUIT:
			task.params.work_anim = CrewTask.Anim.POINT
			if leader == null or leader.held == null:
				if task.needs_target() and not sites.is_empty():
					task.assign(-2, _site_point(m.unit, 6.0))
				return
			var tree: Vector2 = Vector2(leader.held.info.wx, leader.held.info.wz)
			if task.target_pos.distance_to(tree) > 0.5 or task.needs_target():
				var side: Vector2 = (tree - leader.task.pos).orthogonal().normalized()
				var dist: float = 5.0 if m.unit.kind == CrewPlan.Kind.SPOTTER else 7.0
				task.assign(-2, tree)
				task.stand = tree + side * dist + (leader.task.pos - tree).normalized() * 2.0
		CrewPlan.Kind.CARRIER:
			task.params.work_anim = CrewTask.Anim.IDLE
			if task.state == CrewTask.State.WORK and task.time_in_state > 2.5:
				m.carry = not m.carry
				task.drop()
			if task.needs_target() and not sites.is_empty():
				if m.carry or leader == null or leader.held == null:
					task.assign(-2, _site_point(m.unit, 9.0))
				else:
					var tree2: Vector2 = Vector2(leader.held.info.wx, leader.held.info.wz)
					task.assign(-2, tree2)
					task.stand = tree2 + (leader.task.pos - tree2).normalized() * 3.5
		_:
			pass


func _leader_of(m: Member) -> Member:
	var want: CrewPlan.Kind = (
		CrewPlan.Kind.SAWYER
		if m.unit.kind in [CrewPlan.Kind.SPOTTER, CrewPlan.Kind.CARRIER]
		else CrewPlan.Kind.LABORER
	)
	var idx: int = m.unit.index
	var id: int = int(want) * 1000 + idx
	if _members.has(id):
		return _members[id]
	for other: Member in _members.values():
		if other.unit.kind == want and other.unit.site == m.unit.site:
			return other
	return null


func _on_hit(m: Member) -> void:
	hits += 1
	if m.held == null:
		return
	var h: Held = m.held
	h.progress = clampf(
		float(m.task.cycles + 1) / float(maxi(m.task.params.min_cycles, 1)), 0.0, 1.0
	)
	h.shake_v += SHAKE_KICK * SHAKE_SPRING * 0.12
	var base: Vector3 = h.pivot.position
	var toward: Vector3 = _local(m.task.pos.x, base.y, m.task.pos.y) - base
	toward.y = 0.0
	var dir: Vector3 = toward.normalized() if toward.length_squared() > 1e-4 else Vector3.FORWARD
	h.axis = Vector3.UP.cross(-dir).normalized()
	_update_notch(h, dir)
	if m.dist < CrewPlan.HALF_ANIM_RANGE and effects != null:
		var at: Vector3 = base + dir * 0.45 + Vector3.UP * NOTCH_HEIGHT * h.info.scale
		match m.unit.kind:
			CrewPlan.Kind.LABORER, CrewPlan.Kind.SAWYER, CrewPlan.Kind.HARVESTER:
				effects.chips(at, toward)
	if m.dist < HIT_SOUND_RANGE and m.unit.kind == CrewPlan.Kind.LABORER:
		AudioManager.play(AudioCues.CREW_AXE, base + Vector3.UP)


## Der bearbeitete Baum fällt (weg von der Einheit). true, wenn die Fall-Animation lief.
func _fell(m: Member) -> bool:
	var h: Held = m.held
	if h == null:
		return false
	var base: Vector3 = h.pivot.position
	var away: Vector3 = base - _local(m.task.pos.x, base.y, m.task.pos.y)
	away.y = 0.0
	if away.length_squared() < 1e-4:
		away = FallWave.fall_direction(h.info.yaw)
	var height: float = ForestCells.TREE_HEIGHT * h.info.height_scale()
	var ok: bool = (
		effects != null
		and effects.fall_tree(h.mesh, h.tint, base, h.basis, away.normalized(), height)
	)
	if not ok and m.dist < CrewPlan.FIGURE_RANGE and effects != null:
		m.pending_fall = true
		return false
	m.pending_fall = false
	trees_felled += 1
	m.since_fell += 1
	_retired[h.info.key()] = h.info.rank
	_taken.erase(h.info.key())
	h.pivot.queue_free()
	m.held = null
	if m.unit.kind == CrewPlan.Kind.LABORER and m.since_fell % 3 == 0:
		m.carry = true
	return ok


## Gibt den Baum eines Mitglieds frei; [param fall_if_due]: ist er fällig, fällt er jetzt.
func _release(m: Member, fall_if_due: bool) -> void:
	if m.held == null:
		return
	if fall_if_due and m.held.info.rank < streamer.felled_eff:
		_fell(m)
		return
	var key: int = m.held.info.key()
	_taken.erase(key)
	streamer.set_reserved(key, false)
	m.held.pivot.queue_free()
	m.held = null
	m.pending_fall = false


## Gefallene Bäume bleiben reserviert, bis die Welle an ihrem Rang vorbei ist.
func _release_retired() -> void:
	if _retired.is_empty():
		return
	var thr: float = streamer.count_eff
	for key: int in _retired.keys():
		if _retired[key] < thr:
			streamer.set_reserved(key, false)
			_retired.erase(key)


func _hold(t: ForestCells.TreeInfo, m: Member) -> Held:
	var h: Held = Held.new()
	h.info = t
	# Nah-Modell bis 60 m (die Crew steht im Blick), sonst das Modell des Waldes dort.
	h.mesh = streamer.near_mesh(t.variant) if m.dist < 60.0 else streamer.fall_mesh(t, _cam)
	h.tint = streamer.leaf_tint(t)
	h.basis = streamer.tree_basis(t)
	h.pivot = Node3D.new()
	h.pivot.name = "Held%d" % m.unit.id()
	h.pivot.position = _local(t.wx, t.wy, t.wz)
	var mmi: MultiMeshInstance3D = FellingEffects.tree_instance(h.mesh, h.tint, h.basis)
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if m.dist < 40.0
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	h.pivot.add_child(mmi)
	h.notch = MeshInstance3D.new()
	h.notch.mesh = _notch_mesh
	h.notch.material_override = ToonMesh.material()
	h.notch.visible = false
	h.pivot.add_child(h.notch)
	add_child(h.pivot)
	return h


func _update_notch(h: Held, toward: Vector3) -> void:
	var s: float = h.info.scale
	var r: float = ForestCells.TRUNK_RADIUS * s
	h.notch.visible = h.progress > 0.01
	var yaw: float = atan2(toward.x, toward.z)
	var depth: float = lerpf(0.25, 1.0, h.progress)
	h.notch.transform = Transform3D(
		Basis(Vector3.UP, yaw).scaled(Vector3(r * 1.5, r * 1.2 * depth + 0.1, r * depth)),
		toward * r * 0.55 + Vector3.UP * NOTCH_HEIGHT * s
	)


func _budget(skeletal: Array[Member], dt: float) -> void:
	skeletal.sort_custom(func(a: Member, b: Member) -> bool: return a.dist < b.dist)
	var shown: int = 0
	for m: Member in skeletal:
		var stride: int = CrewPlan.anim_stride(m.dist, stop_motion)
		var visible_now: bool = stride > 0 and shown < CrewPlan.SKELETON_BUDGET and m.node != null
		if m.node == null:
			continue
		m.node.visible = visible_now
		if not visible_now:
			continue
		shown += 1
		var near_shadow: bool = m.dist < SHADOW_RANGE
		if near_shadow != m.shadow:
			m.shadow = near_shadow
			for g: GeometryInstance3D in m.geoms:
				g.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					if near_shadow
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
		_place_figure(m)
		m.stride_acc += dt
		if _frame % stride == m.unit.id() % stride:
			_animate_figure(m, m.stride_acc)
			m.stride_acc = 0.0
	skeletons_visible = shown
	for m: Member in _members.values():
		if m.held != null:
			_shake(m.held, dt)


func _place_figure(m: Member) -> void:
	var p: Vector2 = m.task.pos
	m.node.position = _local(p.x, _ground(p), p.y)
	m.node.rotation = Vector3(0.0, m.task.heading + PI, 0.0)


func _animate_figure(m: Member, dt: float) -> void:
	var anim: CrewTask.Anim = m.task.anim()
	if m.carry and anim == CrewTask.Anim.WALK:
		anim = CrewTask.Anim.CARRY
	var log_node: Node = m.node.find_child("CarriedLog", true, false)
	if log_node != null:
		(log_node as Node3D).visible = m.carry and anim == CrewTask.Anim.CARRY
	if m.unit.kind == CrewPlan.Kind.MECH:
		var mech_anim: String = (
			"Punch"
			if anim == CrewTask.Anim.WORK
			else ("Walk" if anim == CrewTask.Anim.WALK else "Idle")
		)
		CrewFigures.play(m.node, mech_anim)
	else:
		var name_a: String = CrewFigures.HUMAN_ANIMS[anim]
		if m.unit.kind == CrewPlan.Kind.SAWYER and anim == CrewTask.Anim.WORK:
			name_a = "Punch"
		CrewFigures.play(m.node, name_a)
	if anim == CrewTask.Anim.WORK and m.unit.kind in [CrewPlan.Kind.LABORER, CrewPlan.Kind.MECH]:
		# Der Hieb trifft im Takt der Logik (Treffer bei hit_at des Zyklus).
		CrewFigures.seek_phase(m.node, m.task.cycle_phase())
	else:
		CrewFigures.advance(m.node, dt)


func _shake(h: Held, dt: float) -> void:
	h.shake_v += (-SHAKE_SPRING * h.shake - SHAKE_DAMP * h.shake_v) * dt
	h.shake += h.shake_v * dt
	h.pivot.basis = Basis(h.axis, h.shake) if absf(h.shake) > 1e-5 else Basis.IDENTITY


## Maschinen-Szenen (Harvester, nahe Drohnen, Bulldozer) und ferne Drohnen.
func _place_machines(dt: float) -> void:
	var drones: Array[Member] = []
	var beams: Array[Transform3D] = []
	for id: int in _order:
		var m: Member = _members[id]
		match m.unit.kind:
			CrewPlan.Kind.HARVESTER, CrewPlan.Kind.BULLDOZER:
				_place_vehicle(m, dt)
			CrewPlan.Kind.DRONE:
				drones.append(m)
	drones.sort_custom(func(a: Member, b: Member) -> bool: return a.dist < b.dist)
	var far: Array[Transform3D] = []
	for i: int in drones.size():
		var m: Member = drones[i]
		var xf: Transform3D = _drone_transform(m)
		var near: bool = i < DRONE_SCENES and m.dist < CrewPlan.FIGURE_RANGE * 1.5
		if m.node != null:
			m.node.visible = near
			if near:
				m.node.transform = Transform3D(
					xf.basis.scaled(Vector3.ONE * CrewFigures.DRONE_SCALE), xf.origin
				)
				var working: bool = m.task.state == CrewTask.State.WORK
				CrewFigures.play(
					m.node,
					(
						"Fire"
						if working
						else ("Fly" if m.task.state == CrewTask.State.WALK else "Hover")
					)
				)
				CrewFigures.advance(m.node, dt)
		if not near and m.dist < CrewPlan.MACHINE_RANGE:
			far.append(
				Transform3D(xf.basis.scaled(Vector3.ONE * CrewFigures.DRONE_SCALE), xf.origin)
			)
		if (
			m.task.state == CrewTask.State.WORK
			and m.held != null
			and m.dist < CrewPlan.MACHINE_RANGE
		):
			var top: Vector3 = (
				m.held.pivot.position
				+ Vector3.UP * (ForestCells.CROWN_CENTER_Y * m.held.info.height_scale())
			)
			var from: Vector3 = xf.origin + Vector3.UP * 0.4
			beams.append(CrewProps.beam(from, top, 0.14))
	_fill_mm(_drone_mm, far)
	_fill_mm(_beam_mm, beams)


func _drone_transform(m: Member) -> Transform3D:
	var p: Vector2 = m.task.pos
	var crown: float = ForestCells.TREE_HEIGHT * 1.35 + DRONE_HOVER
	if m.held != null:
		crown = ForestCells.TREE_HEIGHT * m.held.info.height_scale() + DRONE_HOVER
	var bob: float = sin(_time * 2.3 + float(m.unit.index)) * 0.4
	var y: float = _ground(p) + crown + bob
	return Transform3D(Basis(Vector3.UP, m.task.heading), _local(p.x, y, p.y))


func _place_vehicle(m: Member, dt: float) -> void:
	if m.node == null:
		return
	var visible_now: bool = m.dist < CrewPlan.MACHINE_RANGE
	m.node.visible = visible_now
	if not visible_now:
		return
	var p: Vector2 = m.task.pos
	var push: float = 0.0
	if m.unit.kind == CrewPlan.Kind.BULLDOZER and m.task.state == CrewTask.State.WORK:
		# Das Schild drückt: kleines Vor und Zurück im Takt.
		push = sin(m.task.cycle_phase() * TAU) * 0.35
	var fwd: Vector2 = Vector2(-sin(m.task.heading), -cos(m.task.heading))
	var q: Vector2 = p + fwd * push
	var n: Vector3 = terrain.normal(q.x, q.y) if terrain != null else Vector3.UP
	var b: Basis = Basis(Vector3.UP, m.task.heading)
	var tilt: Basis = (
		Basis(Vector3.UP.cross(n).normalized(), Vector3.UP.angle_to(n))
		if n.dot(Vector3.UP) < 0.999
		else Basis.IDENTITY
	)
	m.node.transform = Transform3D(
		tilt * b * Basis.from_scale(m.node.scale), _local(q.x, _ground(q), q.y)
	)
	if m.unit.kind == CrewPlan.Kind.HARVESTER:
		var anim: String = "Idle"
		match m.task.state:
			CrewTask.State.WALK:
				anim = "Drive"
			CrewTask.State.SETUP:
				anim = "Reach"
			CrewTask.State.WORK:
				anim = "Grab" if m.task.cycles == 0 else "Cut"
			CrewTask.State.FELL:
				anim = "Lift"
		CrewFigures.play(m.node, anim)
		if m.dist < CrewPlan.FIGURE_RANGE:
			CrewFigures.advance(m.node, dt)


## Holz-Lkw (P4) und Kolonnen (P6) auf den zwei Hauptstraßen nächst dem Spieler.
func _update_road(_dt: float) -> void:
	var nt: int = 0
	var nc: int = 0
	for u: CrewPlan.Unit in units:
		if u.kind == CrewPlan.Kind.TRUCK:
			nt += 1
		elif u.kind == CrewPlan.Kind.CONVOY:
			nc += 1
	_fill_mm(_truck_mm, _road_transforms(nt, 0.0))
	_fill_mm(_convoy_mm, _road_transforms(nc, 0.37))


func _road_transforms(n: int, phase0: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if n <= 0 or _spokes.is_empty() or not (rho > 0.0) or is_inf(rho):
		return out
	var spoke: float = CrewPlan.nearest_spoke(pattern, _player_w.x, _player_w.y)
	for i: int in n:
		var phase: float = fposmod(phase0 + float(i) / float(n), 1.0)
		var pose: Vector3 = CrewPlan.road_pose(spoke, rho, _time, phase, i % 2 == 0)
		var w: Vector2 = Vector2(pose.x, pose.y)
		if w.distance_to(_player_w) > CrewPlan.MACHINE_RANGE:
			continue
		var y: float = _ground(w)
		out.append(Transform3D(Basis(Vector3.UP, pose.z), _local(w.x, y, w.y)))
	return out


## Flammensaum (P5), Orbitallaser (P9), Nanobot-Glitzern (P10).
func _update_effects() -> void:
	var flames: Array[Transform3D] = []
	var smoke: Array[Transform3D] = []
	var lasers: Array[Transform3D] = []
	var nano_sites: Dictionary[int, bool] = {}
	for u: CrewPlan.Unit in units:
		if u.site >= sites.size():
			continue
		var site: Vector2 = sites[u.site]
		var dir: Vector2 = site.normalized() if site.length() > 1.0 else Vector2(0.0, -1.0)
		var tangent: Vector2 = dir.orthogonal()
		match u.kind:
			CrewPlan.Kind.BURN:
				for k: int in FLAMES_PER_SITE:
					var along: float = (float(k) / float(FLAMES_PER_SITE - 1) - 0.5) * FLAME_SPAN
					var w: Vector2 = site + tangent * along + dir * (CrewPlan.SITE_INSET + 1.5)
					var flick: float = 0.8 + 0.35 * sin(_time * 9.0 + float(k) * 1.7)
					var sc: Vector3 = Vector3(1.0, flick, 1.0) * (0.9 + 0.25 * float(k % 3))
					flames.append(
						Transform3D(
							Basis(Vector3.UP, float(k)).scaled(sc), _local(w.x, _ground(w), w.y)
						)
					)
				var sw: Vector2 = site + dir * 10.0
				smoke.append(
					Transform3D(
						Basis.from_scale(Vector3.ONE * 0.45), _local(sw.x, _ground(sw), sw.y)
					)
				)
			CrewPlan.Kind.LASER:
				var wander: float = sin(_time * 0.35 + float(u.index) * 2.1) * LASER_WANDER
				var lw: Vector2 = (
					site
					+ tangent * (wander + (float(u.index) - 2.0) * 18.0)
					+ dir * (CrewPlan.SITE_INSET + 3.0)
				)
				var base: Vector3 = _local(lw.x, _ground(lw), lw.y)
				lasers.append(Transform3D(Basis.from_scale(Vector3(2.2, LASER_LENGTH, 2.2)), base))
			CrewPlan.Kind.NANO:
				nano_sites[u.site] = true
	_fill_mm(_flame_mm, flames)
	_fill_mm(_smoke_mm, smoke)
	_fill_mm(_laser_mm, lasers)
	for i: int in _glitter.size():
		var on: bool = nano_sites.has(i) and i < sites.size()
		_glitter[i].emitting = on
		_glitter[i].visible = on
		if on:
			var s: Vector2 = sites[i]
			var d: Vector2 = s.normalized() if s.length() > 1.0 else Vector2(0.0, -1.0)
			var g: Vector2 = s + d * 9.0
			_glitter[i].position = _local(g.x, _ground(g) + 3.0, g.y)


## 3D-Schleifen an den nächsten arbeitenden Kettensägen und Maschinen.
func _update_audio() -> void:
	var cands: Array[Array] = []
	for m: Member in _members.values():
		if m.dist > LOOP_RANGE or blocked:
			continue
		var kind: String = ""
		match m.unit.kind:
			CrewPlan.Kind.SAWYER:
				kind = "saw" if m.task.state == CrewTask.State.WORK else ""
			CrewPlan.Kind.HARVESTER:
				kind = "buzz" if m.task.state == CrewTask.State.WORK else "motor"
			CrewPlan.Kind.BULLDOZER:
				kind = "motor"
			CrewPlan.Kind.DRONE:
				kind = "drone" if m.dist < 60.0 else ""
		if kind != "":
			cands.append(
				[m.dist, kind, _local(m.task.pos.x, _ground(m.task.pos) + 1.0, m.task.pos.y)]
			)
	cands.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as float) < (b[0] as float))
	var pos: Array[Vector3] = []
	var kinds: PackedStringArray = PackedStringArray()
	for c: Array in cands.slice(0, AudioManager.CREW_LOOPS):
		kinds.append(c[1] as String)
		pos.append(c[2] as Vector3)
	AudioManager.set_crew_loops(pos, kinds)


func _refresh_sites() -> void:
	var moved: bool = _player_w.distance_to(_sites_at) > SITE_STEP
	var grown: bool = _sites_rho <= 0.0 or absf(rho - _sites_rho) > maxf(_sites_rho * 0.02, 1.0)
	if not moved and not grown:
		return
	_sites_at = _player_w
	_sites_rho = rho
	sites = CrewPlan.sites(pattern, terrain, rho, _player_w.x, _player_w.y)


## Übernimmt die geplanten Einheiten: neue Mitglieder anlegen, entfallene abbauen.
func _apply_units(p_units: Array[CrewPlan.Unit]) -> void:
	units = p_units
	var want: Dictionary[int, CrewPlan.Unit] = {}
	for u: CrewPlan.Unit in p_units:
		want[u.id()] = u
	for id: int in _members.keys():
		if not want.has(id):
			var m: Member = _members[id]
			_release(m, true)
			if m.node != null:
				m.node.queue_free()
			_members.erase(id)
	for id: int in want.keys():
		if _members.has(id):
			_members[id].unit.site = want[id].site
			continue
		_members[id] = _new_member(want[id])
	_order = _members.keys()
	_order.sort()


func _new_member(u: CrewPlan.Unit) -> Member:
	var m: Member = Member.new()
	m.unit = u
	m.variant = u.index * 3 + int(u.kind)
	m.task = CrewTask.new(CrewTask.params_for(u.kind), _spawn_point(u))
	m.task.heading = float(u.index) * 1.3
	match u.kind:
		CrewPlan.Kind.MECH:
			m.node = CrewFigures.mech(u.index)
		CrewPlan.Kind.HARVESTER:
			m.node = CrewFigures.machine(CrewFigures.HARVESTER, 1.0, "extra_harvester")
		CrewPlan.Kind.DRONE:
			if u.index < DRONE_SCENES:
				m.node = CrewFigures.machine(
					CrewFigures.DRONE, CrewFigures.DRONE_SCALE, "crew_drone"
				)
		CrewPlan.Kind.BULLDOZER:
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = _dozer_mesh
			m.node = mi
		_:
			if CrewPlan.is_skeletal(u.kind):
				m.node = CrewFigures.human(u.kind, m.variant)
	if m.node != null:
		m.node.name = "Crew%d" % u.id()
		m.node.set_meta("tris", CrewFigures.triangles(m.node))
		m.node.visible = false
		add_child(m.node)
		for gi: Node in m.node.find_children("*", "GeometryInstance3D", true, false):
			m.geoms.append(gi as GeometryInstance3D)
			(gi as GeometryInstance3D).cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if u.kind != CrewPlan.Kind.DRONE
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
	return m


## Startpunkt einer neuen Einheit: an ihrer Stelle, etwas verteilt (deterministisch).
func _spawn_point(u: CrewPlan.Unit) -> Vector2:
	if sites.is_empty():
		return _player_w
	return _site_point(u, 4.0 + float(u.index % 4) * 2.0)


func _site_point(u: CrewPlan.Unit, back: float) -> Vector2:
	var s: Vector2 = sites[u.site % sites.size()]
	var dir: Vector2 = s.normalized() if s.length() > 1.0 else Vector2(0.0, -1.0)
	var side: float = (float((u.id() * 37) % 11) / 10.0 - 0.5) * 10.0
	return s - dir * back + dir.orthogonal() * side


func _obstacles_at(p: Vector2, kind: CrewPlan.Kind) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if kind == CrewPlan.Kind.DRONE:
		return out
	var f: float = streamer.felled_eff
	var hand: HandFelled = streamer.hand
	var standing: Callable = func(t: ForestCells.TreeInfo) -> bool:
		return t.rank >= f and not hand.is_felled(t.key(), t.wx, t.wz)
	for t: ForestCells.TreeInfo in streamer.cells.trees_in_radius(
		p.x, p.y, OBSTACLE_RADIUS, standing
	):
		out.append(Vector3(t.wx, t.wz, PlayerMotion.trunk_radius(t.scale)))
	return out


func _ground(p: Vector2) -> float:
	return terrain.height(p.x, p.y) if terrain != null else 0.0


func _local(wx: float, y: float, wz: float) -> Vector3:
	return Vector3(wx - origin.x, y, wz - origin.z)


func _fill_mm(mmi: MultiMeshInstance3D, xfs: Array[Transform3D]) -> void:
	var mm: MultiMesh = mmi.multimesh
	var n: int = mini(xfs.size(), mm.instance_count)
	for i: int in n:
		mm.set_instance_transform(i, xfs[i])
	mm.visible_instance_count = n
	mmi.visible = n > 0


## Blockade auf die Hauptstraße stellen (jedes Bild, billig).
func _place_blockade() -> void:
	var spoke: float = CrewPlan.nearest_spoke(pattern, _player_w.x, _player_w.y)
	var r: float = clampf(_player_w.length(), rho * 0.35, rho * 1.1)
	var w: Vector2 = Vector2(cos(spoke), sin(spoke)) * r
	_blockade_node.position = _local(w.x, _ground(w), w.y)
	_blockade_node.rotation.y = atan2(-cos(spoke), -sin(spoke))
