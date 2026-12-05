class_name CrewView
extends Node3D
## Sichtbare Belegschaft an der Rodungsfront nahe dem Spieler (M5.5 Teil 4, „CrewDirector“,
## Konzept 5.1–5.5): Termiten, Specht, Eichhörnchen und Biber ([CrewAnimals]), Tagelöhner,
## Kettensägen-Trupps, Bulldozer, Harvester, Bulldozer-Paare mit Ankerkette ([CrewChains]), dazu
## Holz-Lkw auf der nächsten Hauptstraße und der Flammensaum der Brandrodung.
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
##   keine Figuren; Lkw, Flammen und Kettenglieder als MultiMesh.
## - Ton: Axthiebe als 3D-Geräusch, Kettensägen und Motoren als 3D-Schleifen an den nächsten
##   arbeitenden Einheiten ([method AudioManager.set_crew_loops]).
## Positionen sind Welt-x/z ([CrewTask]); gezeichnet wird lokal zum [WorldOrigin].
##
## Playtest-Runde 2 (A2): Wege um Wald, Wasser und Gebäude ([CrewRoute], [CrewNav]), Standplatz
## auf der gerodeten Seite und frei von anderen Einheiten, Einsatzstellen bleiben stehen, bis
## der Spieler weit weg ist, Füße und Räder auf dem Gelände ([CrewPose]), Fernfiguren und
## Mindestgröße statt Verschwinden ([CrewLod]); Lkw-Strecken siehe [CrewRoad].

## Spieler muss so weit (m) gelaufen sein, bis die Einsatzstellen neu bestimmt werden.
const SITE_STEP: float = 10.0
## Neue Ziele je Bild (verteilt die Suche über mehrere Bilder).
const CLAIMS_PER_FRAME: int = 2
## Pause (s) nach einer erfolglosen Baum-Suche, bevor dieselbe Einheit es wieder versucht.
const CLAIM_RETRY_S: float = 0.4
const FRESH_WALK_M: float = 6.0  # neue Crews starten so weit (m) vor dem ersten Baum
## Ein unerreichbarer Baum (kein Standplatz, kein Weg) wird so lange (s) übergangen.
const SKIP_S: float = 20.0
## Unter so vielen Bäumen mit den kleinsten Rängen wählen Maschinen bzw. Menschen den nächsten.
const PICK_MACHINES: int = 4
const PICK_HANDS: int = 2
## Tiere sind klein und langsam: Sie suchen näher (Umkreis in m) und wählen unter mehr Bäumen.
const ANIMAL_CLAIM_RADIUS: float = 22.0
const PICK_ANIMALS: int = 6
## Wände für die Wegsuche: Umkreis (m) um die Einsatzstellen bzw. das Werk.
const WALL_RADIUS: float = 260.0
## Hindernisse (Stämme) um gehende Figuren alle … s neu.
const OBSTACLE_REFRESH: float = 0.3
## Startraster der Fahrzeuge: Spalten, Abstand der Spalten und Reihen (m).
const VEHICLE_COLS: int = 5
const VEHICLE_COL_M: float = 12.0
const VEHICLE_ROW_M: float = 18.0
const OBSTACLE_RADIUS: float = 3.5
## Flammen je Brandstelle, Länge des Saums (m).
const FLAMES_PER_SITE: int = 12
const FLAME_SPAN: float = 36.0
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
## Arbeitsbereich einer Einsatzstelle für die sichtbare Fall-Welle (m) und Zahl der Bereiche
## (Shader-Globals `crew_zone_0..3`).
const ZONE_RADIUS: float = 50.0
const ZONE_COUNT: int = 4
## Abstand der Wand-Prüfungen in s (Befund R3-07).
const WALL_CHECK_S: float = 0.5

## Zuletzt gesetzte Arbeitsbereiche (x, z lokal, Radius, 0) für Tests (headless liefert der
## RenderingServer nichts zurück).
static var zones_written: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var streamer: ForestStreamer = null
var effects: FellingEffects = null
var pattern: ClearingPattern = null
## Einheiten (zuletzt geplant) und Einsatzstellen (Welt-x/z).
var units: Array[CrewPlan.Unit] = []
var sites: Array[Vector2] = []
## Zwischenspeicher der Baum-Auswahl (Paket P, [ClaimCache]).
var claim_cache: ClaimCache = ClaimCache.new()
## Wartende fällige Bäume im Sichtkreis, die Figuren selbst fällen (Paket K3).
var pending: CrewPending = CrewPending.new()
## Widerstand aktiv: alle stehen herum.
var blocked: bool = false
var blockade: bool = false
var rho: float = 0.0
## Holzannahmen des Werks und Werkstor (Welt-x/z, M5.7 Teil 3): Ziele der Holz-Lkw
## ([method CrewPlan.truck_route]); leer = Pendeln vom Lager zur Front.
var truck_depots: PackedVector2Array = PackedVector2Array()
var truck_exits: PackedVector2Array = PackedVector2Array()
var truck_gate: Vector2 = Vector2.ZERO
## Wände (lokal) im Umkreis: `func(center: Vector3, r: float) -> PackedFloat32Array`
## ([method GameWorld.walls_near]); ungültig = keine Wände.
var wall_source: Callable = Callable()
## Befahrbarkeit für die Wegsuche (Rodung, Wasser, Steigung, Wände).
var nav: CrewNav = CrewNav.new()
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
var _chain_mm: MultiMeshInstance3D
var _chain_far_mm: MultiMeshInstance3D
var _flame_mm: MultiMeshInstance3D
var _smoke_mm: MultiMeshInstance3D
var _blockade_node: Node3D
var _trucks: CrewMachines.Trucks
## Nach [method reset]: Mitglieder an die (neu bestimmten) Stellen setzen.
var _respawn: bool = false
## Anker (θ) der Einsatzstellen; NAN = neu bestimmen.
var _anchor: float = NAN
## Übergangene Bäume (Schlüssel → Zeit, ab der sie wieder zählen).
var _skip: Dictionary[int, float] = {}
## Prüfsumme der zuletzt übernommenen Wände und nächster Prüfzeitpunkt (Befund R3-07).
var _wall_sig: int = 0
var _wall_check_at: float = 0.0
var _lod: CrewLod
var _road: CrewRoad
## Senkrechtes Sichtfeld (Grad) und Bildhöhe (Pixel) für die Mindestgröße.
var _fov: float = 75.0
var _view_px: float = 720.0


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
	## Wartezeit (s) in der Kolonne ([CrewSpread]).
	var wait: float = 0.0
	## Frühester Zeitpunkt der nächsten Baum-Suche nach einem Fehlschlag (Paket P).
	var retry_at: float = 0.0
	var fresh: bool = true  # bis zur ersten erfolgreichen Baum-Suche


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
	## Kerbenhöhe als Faktor auf [constant NOTCH_HEIGHT] (Tiere nagen tiefer bzw. höher).
	var notch_k: float = 1.0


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
	nav = CrewNav.new(pattern, p_terrain)
	_lod = CrewLod.new(self)
	_road = CrewRoad.new()
	_trucks = CrewMachines.Trucks.new(self)
	_truck_mm = CrewProps.make_mm(self, "Trucks", AssetMeshes.mesh_for("extra_timber_truck"), 12)
	var chain_cap: int = (
		(CrewPlan.KINDS[CrewPlan.Kind.CHAIN]["cap"] as int) * CrewChains.MAX_SEGMENTS
	)
	_chain_mm = CrewChains.make_mm(self, "Chains", false, chain_cap)
	_chain_far_mm = CrewChains.make_mm(self, "ChainsFar", true, chain_cap)
	_flame_mm = CrewProps.make_mm(
		self, "Flames", CrewProps.flame_mesh(), FLAMES_PER_SITE * CrewPlan.SITE_COUNT
	)
	_smoke_mm = CrewProps.make_mm(
		self, "Smoke", MachineExtrasView.smoke_mesh(), CrewPlan.SITE_COUNT * 2
	)
	_blockade_node = CrewProps.blockade(self)


## Neuer Plan aus dem Spielstand (bei jedem Takt; billig, solange sich nichts ändert).
func update_plan(state: GameState, rate: float, p_rho: float, resistance: String) -> void:
	rho = p_rho
	pending.world_rate = rate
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
		CrewSpread.spread_spawn(self)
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
	pending.reset(self)
	for id: int in _members.keys():
		_release(_members[id], false)
	for key: int in _retired.keys():
		streamer.set_reserved(key, false)
	_retired.clear()
	_taken.clear()
	_skip.clear()
	_sites_at = Vector2(INF, INF)
	_anchor = NAN
	_respawn = true
	for m: Member in _members.values():
		m.task.drop()
		m.carry = false


## Der Render-Ursprung wurde verlagert (Positionen sind Welt-x/z, nur Knoten nachziehen).
func shift_origin(_delta: Vector3) -> void:
	pending.shift(self)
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
	var pick: Member = null
	for id: int in _order:
		var m: Member = _members[id]
		if m.unit.kind != kind or m.held == null:
			continue
		# Wer gerade arbeitet, ist das bessere Motiv als jemand, der noch unterwegs ist.
		if (
			pick == null
			or (m.task.state == CrewTask.State.WORK and pick.task.state != CrewTask.State.WORK)
		):
			pick = m
	if pick == null:
		return out
	out.append(_local(pick.task.pos.x, _ground(pick.task.pos), pick.task.pos.y))
	out.append(_local(pick.held.info.wx, pick.held.info.wy, pick.held.info.wz))
	return out


## Lage (lokal) einer arbeitenden Einheit der Art [param kind] und ihr Abstand zum Baum (m),
## für Tests: [Position, Stammfuß]; leer, wenn keine arbeitet.
func working_member(kind: CrewPlan.Kind) -> Array[Vector2]:
	for id: int in _order:
		var m: Member = _members[id]
		if m.unit.kind == kind and m.held != null and m.task.state == CrewTask.State.WORK:
			return [m.task.pos, Vector2(m.held.info.wx, m.held.info.wz)]
	return []


## Zahl der Fernfiguren im letzten Bild (Tests, Screenshots).
func far_figures() -> int:
	return _lod.count()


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
	for mmi: MultiMeshInstance3D in [_truck_mm, _chain_mm, _chain_far_mm, _flame_mm, _smoke_mm]:
		if mmi.visible:
			var tris: int = AssetMeshes.triangle_count(mmi.multimesh.mesh)
			total += tris * mmi.multimesh.visible_instance_count
	return total + _trucks.triangles() + _lod.triangles()


func _process(delta: float) -> void:
	if not running:
		return
	_tick(minf(delta, 0.1))


func _tick(dt: float) -> void:
	_time += dt
	_frame += 1
	if streamer == null:
		return
	var f: float = streamer.front_eff
	nav.felled = f
	_refresh_walls()
	_read_view()
	var claims: int = 0
	claim_cache.begin_frame()
	var skeletal: Array[Member] = []
	# Paket Q (H12): Kolonnen-Tempo vor dem Schritt, Überlappungen danach auflösen.
	CrewSpread.before_step(self, dt)
	for id: int in _order:
		var m: Member = _members[id]
		# Abstand zur Kamera in 3D (aus der Luft zählt die Höhe mit).
		var lp: Vector3 = _local(m.task.pos.x, _ground(m.task.pos), m.task.pos.y)
		m.dist = lp.distance_to(_cam)
		if CrewPlan.is_skeletal(m.unit.kind):
			skeletal.append(m)
		claims += _step_member(m, dt, f, claims < CLAIMS_PER_FRAME)
	CrewSpread.after_step(self)
	pending.update(self, dt)
	_budget(skeletal, dt)
	CrewPlace.machines(self, dt)
	_road.update(self, dt)
	CrewEffects.update(self)
	CrewPlace.audio(self)
	_release_retired()
	_publish_zones()
	_blockade_node.visible = blockade and not sites.is_empty()
	if _blockade_node.visible:
		CrewRoad.place_blockade(self)


## Arbeitsbereiche der Crews für die Fall-Welle (Paket P): Einzelbäume kippen sichtbar nur im
## Umkreis [constant ZONE_RADIUS] einer Einsatzstelle (Shader `fall_zone`, lokale Koordinaten).
func _publish_zones() -> void:
	for i: int in ZONE_COUNT:
		var z: Vector4 = Vector4.ZERO
		if i < sites.size() and not units.is_empty():
			var lp: Vector3 = _local(sites[i].x, 0.0, sites[i].y)
			z = Vector4(lp.x, lp.z, ZONE_RADIUS, 0.0)
		zones_written[i] = z
		RenderingServer.global_shader_parameter_set("crew_zone_%d" % i, z)


## Sichtfeld und Bildhöhe der aktiven Kamera (Mindestgröße der Fernstufe).
func _read_view() -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		_fov = cam.fov
	if vp != null:
		_view_px = maxf(vp.get_visible_rect().size.y, 1.0)


## Ein Mitglied einen Schritt weiter; gibt 1 zurück, wenn es einen Baum gesucht hat.
func _step_member(m: Member, dt: float, f: float, may_claim: bool) -> int:
	var task: CrewTask = m.task
	var claimed: int = 0
	var claims_trees: bool = CrewPlan.KINDS[m.unit.kind]["claims"] as bool
	if m.pending_fall and m.held != null:
		_fell(m)
	if claims_trees:
		if (
			task.needs_target()
			and may_claim
			and not blocked
			and m.dist < CrewPlan.MACHINE_RANGE
			and m.retry_at <= _time
		):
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
		m.obstacles = _obstacles_at(task.pos)
		if not CrewSpacing.SHAPES.has(m.unit.kind):
			# Menschen und Tiere gehen um Fahrzeuge herum (Paket Q, H12).
			m.obstacles.append_array(CrewSpread.vehicle_obstacles(self, task.pos, OBSTACLE_RADIUS))
	task.step(dt, due, gone, blocked, m.obstacles)
	if gone and m.held != null:
		_release(m, false)
	elif task.stuck_now and m.held != null:
		# Festgefahren (Befund R3-14): Baum freigeben, kurz meiden und neu planen.
		_skip[m.held.info.key()] = _time + SKIP_S
		m.retry_at = _time + CLAIM_RETRY_S
		_release(m, false)
	# Widerstand: Der Baum bleibt stehen, bis die Crew weiterarbeitet (gefällt wird nur von
	# der Einheit am Baum, Playtest-Runde 2, A2).
	if task.hit_now:
		_on_hit(m)
	if task.fell_now and m.held != null:
		_fell(m)
	return claimed


func _claim(m: Member, f: float) -> void:
	if sites.is_empty():
		return
	_expire_skips()
	var site: Vector2 = sites[m.unit.site % sites.size()]
	var machine: bool = m.task.params.drives
	var animal: bool = CrewPlan.is_animal(m.unit.kind)
	var pick: int = PICK_MACHINES if machine else (PICK_ANIMALS if animal else PICK_HANDS)
	var t: ForestCells.TreeInfo = pending.take(m.task.pos)
	if t == null:
		t = CrewPlan.claim(
			streamer.cells,
			streamer.hand,
			f,
			site.x,
			site.y,
			ANIMAL_CLAIM_RADIUS if animal else CrewPlan.CLAIM_RADIUS,
			_taken,
			pick,
			m.task.pos,
			claim_cache
		)
	if t == null:
		# Kein Baum (oder Liste noch nicht gebaut): erst nach einer Weile wieder suchen.
		m.retry_at = _time + CLAIM_RETRY_S
		return
	var tree: Vector2 = Vector2(t.wx, t.wz)
	var prof: CrewNav.Profile = CrewNav.profile_for(m.unit.kind)
	var ok: Callable = nav.checker(prof)
	# Ganzer Grundriss frei von den anderen und der Lkw-Spur (Paket Q, H12). Tiere stehen
	# mit der Schnauze am Stamm: Abstand = Reichweite + Stammradius des Baums.
	var occ: PackedVector3Array = CrewSpread.occupied(self, m)
	var reach: float = m.task.params.stand_dist
	if m.task.params.add_trunk:
		reach += t.trunk_radius()
	var stand: Vector2 = CrewRoute.stand_point(
		tree, reach, m.task.pos, ok, occ, 0.0, CrewSpread.fits(self, m, tree, occ)
	)
	var path: PackedVector2Array = PackedVector2Array()
	if stand.x != INF and m.fresh and not CrewSpacing.SHAPES.has(m.unit.kind):
		m.task.pos = CrewRoute.start_near(m.task.pos, stand, ok, FRESH_WALK_M)
	if stand.x != INF:
		path = CrewRoute.find(m.task.pos, stand, ok)
	if stand.x == INF or path.is_empty():
		# Unerreichbar (Wasser, Hang, Wand, kein Platz): eine Weile übergehen.
		_taken[t.key()] = true
		_skip[t.key()] = _time + SKIP_S
		pending.release(self, t)
		return
	_taken[t.key()] = true
	m.fresh = false
	streamer.set_reserved(t.key(), true)
	m.held = _hold(t, m)
	m.task.assign(t.key(), tree)
	m.task.set_route(stand, path)
	if m.unit.kind == CrewPlan.Kind.LABORER and m.since_fell >= 3:
		m.since_fell = 0


## Übergangene Bäume wieder freigeben, deren Wartezeit um ist.
func _expire_skips() -> void:
	for key: int in _skip.keys():
		if _skip[key] <= _time:
			_skip.erase(key)
			_taken.erase(key)


## Weg einer folgenden Einheit (Einweiser, Träger) zu [param stand].
func _route_follower(m: Member, stand: Vector2) -> void:
	var path: PackedVector2Array = CrewRoute.find(
		m.task.pos, stand, nav.checker(CrewNav.profile_for(m.unit.kind))
	)
	m.task.set_route(stand, path)


## Einweiser und Träger folgen dem Säger ihrer Stelle.
func _follow_leader(m: Member) -> void:
	var task: CrewTask = m.task
	var leader: Member = _leader_of(m)
	match m.unit.kind:
		CrewPlan.Kind.SPOTTER:
			task.params.work_anim = CrewTask.Anim.POINT
			if leader == null or leader.held == null:
				if task.needs_target() and not sites.is_empty():
					task.assign(-2, _site_point(m.unit, 6.0))
				return
			var tree: Vector2 = Vector2(leader.held.info.wx, leader.held.info.wz)
			if task.target_pos.distance_to(tree) > 0.5 or task.needs_target():
				var side: Vector2 = (tree - leader.task.pos).orthogonal().normalized()
				var dist: float = 5.0
				task.assign(-2, tree)
				_route_follower(m, tree + side * dist + (leader.task.pos - tree).normalized() * 2.0)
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
					_route_follower(m, tree2 + (leader.task.pos - tree2).normalized() * 3.5)
		_:
			pass


func _leader_of(m: Member) -> Member:
	var want: CrewPlan.Kind = CrewPlan.Kind.SAWYER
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
		var at: Vector3 = base + dir * 0.45 + Vector3.UP * NOTCH_HEIGHT * h.info.scale * h.notch_k
		match m.unit.kind:
			CrewPlan.Kind.LABORER:
				effects.hit(at, toward, HitFx.profile(ToolSwing.Style.AXE), 1.0, false)
			CrewPlan.Kind.SAWYER, CrewPlan.Kind.HARVESTER:
				effects.hit(at, toward, HitFx.profile(ToolSwing.Style.SAW), 1.0, false)
			CrewPlan.Kind.TERMITE, CrewPlan.Kind.SQUIRREL:
				effects.hit(at, toward, HitFx.profile(ToolSwing.Style.AXE), 0.25, false)
			CrewPlan.Kind.WOODPECKER, CrewPlan.Kind.BEAVER:
				effects.hit(at, toward, HitFx.profile(ToolSwing.Style.AXE), 0.4, false)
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
	if m.unit.kind == CrewPlan.Kind.CHAIN:
		# Die Kette zieht den Baum den Bulldozern entgegen.
		away = -away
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
	if fall_if_due and m.held.info.rank < streamer.front_eff:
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
	h.notch_k = CrewAnimals.NOTCH_K.get(m.unit.kind, 1.0) as float
	# Nah-Modell bis 60 m (die Crew steht im Blick), sonst das Modell des Waldes dort.
	h.mesh = streamer.near_mesh_of(t) if m.dist < 60.0 else streamer.fall_mesh(t, _cam)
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
	h.notch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.notch.visible = false
	h.pivot.add_child(h.notch)
	add_child(h.pivot)
	return h


func _update_notch(h: Held, toward: Vector3) -> void:
	# Dieselbe V-Kerbe wie beim Spieler ([NotchShape]) auf der Rinde des gehaltenen Modells.
	h.notch.visible = h.progress > 0.01
	if not h.notch.visible:
		return
	var fallback: float = h.info.trunk_radius() * ChopTarget.NOTCH_SCALE
	h.notch.mesh = NotchShape.build(
		h.mesh, h.basis, toward, NOTCH_HEIGHT * h.info.scale * h.notch_k, h.progress, fallback
	)


func _budget(skeletal: Array[Member], dt: float) -> void:
	skeletal.sort_custom(func(a: Member, b: Member) -> bool: return a.dist < b.dist)
	var shown: int = 0
	_lod.begin()
	for m: Member in skeletal:
		var stride: int = CrewPlan.anim_stride(m.dist, stop_motion)
		if m.node == null:
			continue
		var tier: CrewPose.Tier = CrewPose.tier(
			m.dist,
			CrewPlan.FIGURE_RANGE if stride > 0 else -1.0,
			CrewPlan.MACHINE_RANGE,
			shown < CrewPlan.SKELETON_BUDGET
		)
		m.node.visible = tier == CrewPose.Tier.SKELETON
		if tier == CrewPose.Tier.FAR:
			# Fernfigur statt Verschwinden (aus der Luft, über dem Skelett-Budget).
			_lod.add(m.unit.kind, _far_transform(m))
		if not m.node.visible:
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
		_place_figure(m, dt)
		m.stride_acc += dt
		if _frame % stride == m.unit.id() % stride:
			_animate_figure(m, m.stride_acc)
			m.stride_acc = 0.0
	skeletons_visible = shown
	_lod.commit()
	for m: Member in _members.values():
		if m.held != null:
			_shake(m.held, dt)


func _place_figure(m: Member, dt: float) -> void:
	if CrewPlan.is_animal(m.unit.kind):
		CrewAnimals.place(self, m, dt)
		return
	var p: Vector2 = m.task.pos
	# Am Hang steht der bergseitige Fuß höher als die Mitte (Playtest-Runde 2, A2).
	m.node.position = _local(p.x, CrewPose.figure_y(_ground_fn(), p), p.y)
	m.node.rotation = Vector3(0.0, m.task.heading + PI, 0.0)


## Lage der Fernfigur: Fußpunkt, Kurs, Mindestgröße.
func _far_transform(m: Member) -> Transform3D:
	var p: Vector2 = m.task.pos
	var animal: bool = CrewPlan.is_animal(m.unit.kind)
	var tall: float = CrewAnimals.FAR_TALL if animal else CrewFigures.BODY_HEIGHT
	var sc: float = CrewPose.min_scale(m.dist, tall, _fov, _view_px)
	var b: Basis = Basis(Vector3.UP, m.task.heading).scaled(Vector3.ONE * sc)
	return Transform3D(b, _local(p.x, _ground(p), p.y))


func _animate_figure(m: Member, dt: float) -> void:
	if CrewPlan.is_animal(m.unit.kind):
		CrewAnimals.animate(m, dt)
		return
	var anim: CrewTask.Anim = m.task.anim()
	if m.carry and anim == CrewTask.Anim.WALK:
		anim = CrewTask.Anim.CARRY
	var log_node: Node = m.node.find_child("CarriedLog", true, false)
	if log_node != null:
		(log_node as Node3D).visible = m.carry and anim == CrewTask.Anim.CARRY
	var name_a: String = CrewFigures.HUMAN_ANIMS[anim]
	if m.unit.kind == CrewPlan.Kind.SAWYER and anim == CrewTask.Anim.WORK:
		name_a = "Punch"
	CrewFigures.play(m.node, name_a)
	if anim == CrewTask.Anim.WORK and m.unit.kind == CrewPlan.Kind.LABORER:
		# Der Hieb trifft im Takt der Logik (Treffer bei hit_at des Zyklus).
		CrewFigures.seek_phase(m.node, m.task.cycle_phase())
	else:
		CrewFigures.advance(m.node, dt)


func _shake(h: Held, dt: float) -> void:
	h.shake_v += (-SHAKE_SPRING * h.shake - SHAKE_DAMP * h.shake_v) * dt
	h.shake += h.shake_v * dt
	h.pivot.basis = Basis(h.axis, h.shake) if absf(h.shake) > 1e-5 else Basis.IDENTITY


func _refresh_sites() -> void:
	var moved: bool = _player_w.distance_to(_sites_at) > SITE_STEP
	var grown: bool = _sites_rho <= 0.0 or absf(rho - _sites_rho) > maxf(_sites_rho * 0.02, 1.0)
	if not moved and not grown:
		return
	_sites_at = _player_w
	var keep: bool = CrewPlan.keep_anchor(_anchor, _player_w.x, _player_w.y, rho)
	if keep and not grown:
		return
	_sites_rho = rho
	if not keep:
		_anchor = CrewPlan.anchor_for(_player_w.x, _player_w.y)
	var old: Array[Vector2] = sites.duplicate()
	var fresh: Array[Vector2] = CrewPlan.sites(
		pattern, terrain, rho, cos(_anchor) * 100.0, sin(_anchor) * 100.0
	)
	sites = CrewPlan.match_sites(old, fresh)
	_update_walls()
	# Stellen, die weit gesprungen sind: Ihre Crew wird versetzt statt quer durch die Welt zu
	# fahren (Playtest-Runde 2, A2).
	var jumped: bool = false
	for m: Member in _members.values():
		if sites.is_empty() or _respawn:
			break
		var site: Vector2 = sites[m.unit.site % sites.size()]
		if m.task.pos.distance_to(site) > CrewPlan.CLAIM_RADIUS + CrewPlan.SITE_JUMP_M:
			_release(m, true)
			m.task.drop()
			m.task.pos = _spawn_point(m.unit)
			jumped = true
	if jumped:
		CrewSpread.spread_spawn(self)


## Wände um die Einsatzstellen und das Werk (Welt-x/z) für die Wegsuche.
func _update_walls() -> void:
	if not wall_source.is_valid() or sites.is_empty():
		nav.set_walls(PackedFloat32Array())
		return
	var c: Vector2 = Vector2.ZERO
	for st: Vector2 in sites:
		c += st / float(sites.size())
	var local: PackedFloat32Array = wall_source.call(_local(c.x, 0.0, c.y), WALL_RADIUS)
	_wall_sig = local.hash()
	nav.set_walls(CrewNav.shifted(local, origin.x, origin.z))


## Prüft höchstens alle [constant WALL_CHECK_S] s, ob sich die Wände um die Einsatzstellen
## geändert haben (neue Bauten, geparkte Fahrzeuge; Befund R3-07), und lädt sie dann neu.
func _refresh_walls() -> void:
	if _time < _wall_check_at:
		return
	_wall_check_at = _time + WALL_CHECK_S
	if not wall_source.is_valid() or sites.is_empty():
		return
	var c: Vector2 = Vector2.ZERO
	for st: Vector2 in sites:
		c += st / float(sites.size())
	var local: PackedFloat32Array = wall_source.call(_local(c.x, 0.0, c.y), WALL_RADIUS)
	if local.hash() != _wall_sig:
		_update_walls()


## Übernimmt die geplanten Einheiten: neue Mitglieder anlegen, entfallene abbauen.
func _apply_units(p_units: Array[CrewPlan.Unit]) -> void:
	units = p_units
	var want: Dictionary[int, CrewPlan.Unit] = {}
	var spawned: bool = false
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
		spawned = true
	_order = _members.keys()
	# Wer zuerst Bäume beansprucht: Maschinen höherer Stufen vor Handarbeit (kompakte Welt:
	# an der kurzen Front reichen die Randbäume nicht für alle), sonst nach Nummer.
	_order.sort_custom(
		func(a: int, b: int) -> bool:
			var ba: int = CrewPlan.KINDS[_members[a].unit.kind]["band"] as int
			var bb: int = CrewPlan.KINDS[_members[b].unit.kind]["band"] as int
			return ba > bb if ba != bb else a < b
	)
	if spawned:
		CrewSpread.spread_spawn(self)


func _new_member(u: CrewPlan.Unit) -> Member:
	var m: Member = Member.new()
	m.unit = u
	m.variant = u.index * 3 + int(u.kind)
	m.task = CrewTask.new(CrewTask.params_for(u.kind), _spawn_point(u))
	m.task.heading = float(u.index) * 1.3
	match u.kind:
		CrewPlan.Kind.HARVESTER:
			m.node = CrewFigures.machine(CrewFigures.HARVESTER, 1.0, "extra_harvester")
			CrewMachines.attach_forwarder(m.node)
		CrewPlan.Kind.CHAIN:
			m.node = CrewChains.build_pair()
		CrewPlan.Kind.TERMITE, CrewPlan.Kind.WOODPECKER:
			m.node = CrewAnimals.create(u.kind)
		CrewPlan.Kind.SQUIRREL, CrewPlan.Kind.BEAVER:
			m.node = CrewAnimals.create(u.kind)
		CrewPlan.Kind.BULLDOZER:
			m.node = CrewFigures.machine(CrewMachines.BULLDOZER, 1.0, "extra_bulldozer")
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
			(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return m


## Startpunkt einer neuen Einheit: an ihrer Stelle, etwas verteilt (deterministisch).
func _spawn_point(u: CrewPlan.Unit) -> Vector2:
	if sites.is_empty():
		return _player_w
	if CrewSpacing.SHAPES.has(u.kind):
		return _vehicle_slot(u)
	return _site_point(u, 4.0 + float(u.index % 4) * 2.0)


## Fahrzeuge starten in einem gemeinsamen Raster hinter der Front (Reihen entlang der Front-
## Normalen, Spalten seitlich), damit viele lange Fahrzeuge nicht im Haufen verklemmen (B2:
## drei Einsatzstellen liegen enger beieinander als ein Fahrzeug-Raster je Stelle breit wäre).
func _vehicle_slot(u: CrewPlan.Unit) -> Vector2:
	var rank: int = 0
	for o: CrewPlan.Unit in units:
		if CrewSpacing.SHAPES.has(o.kind) and o.id() < u.id():
			rank += 1
	var c: Vector2 = Vector2.ZERO
	for st: Vector2 in sites:
		c += st / float(sites.size())
	var dir: Vector2 = c.normalized() if c.length() > 1.0 else Vector2(0.0, -1.0)
	var col: int = rank % VEHICLE_COLS
	var back: float = 8.0 + floorf(float(rank) / float(VEHICLE_COLS)) * VEHICLE_ROW_M
	var side: float = (float(col) - float(VEHICLE_COLS - 1) * 0.5) * VEHICLE_COL_M
	return c - dir * back + dir.orthogonal() * side


func _site_point(u: CrewPlan.Unit, back: float) -> Vector2:
	var s: Vector2 = sites[u.site % sites.size()]
	var dir: Vector2 = s.normalized() if s.length() > 1.0 else Vector2(0.0, -1.0)
	var side: float = (float((u.id() * 37) % 11) / 10.0 - 0.5) * 10.0
	return s - dir * back + dir.orthogonal() * side


func _obstacles_at(p: Vector2) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var f: float = streamer.front_eff
	var hand: HandFelled = streamer.hand
	var standing: Callable = func(t: ForestCells.TreeInfo) -> bool:
		return t.rank >= f and not hand.is_felled(t.key(), t.wx, t.wz)
	for t: ForestCells.TreeInfo in streamer.cells.trees_in_radius(
		p.x, p.y, OBSTACLE_RADIUS, standing
	):
		out.append(Vector3(t.wx, t.wz, t.trunk_radius()))
	return out


func _ground(p: Vector2) -> float:
	return terrain.height(p.x, p.y) if terrain != null else 0.0


## Bodenhöhe als `func(x, z) -> float` für [CrewPose].
func _ground_fn() -> Callable:
	return terrain.height if terrain != null else func(_x: float, _z: float) -> float: return 0.0


func _local(wx: float, y: float, wz: float) -> Vector3:
	return Vector3(wx - origin.x, y, wz - origin.z)


func _fill_mm(mmi: MultiMeshInstance3D, xfs: Array[Transform3D]) -> void:
	var mm: MultiMesh = mmi.multimesh
	var n: int = mini(xfs.size(), mm.instance_count)
	for i: int in n:
		mm.set_instance_transform(i, xfs[i])
	mm.visible_instance_count = n
	mmi.visible = n > 0
